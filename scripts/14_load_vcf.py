#!/usr/bin/env python3.11
"""Core ETL: Stream VCF from S3 → parse → write to Iceberg variants + genotypes tables.

Usage:
    python3.11 14_load_vcf.py --chr 22
    python3.11 14_load_vcf.py --chr X
"""

import argparse
import gzip
import io
import sys
import time
sys.path.insert(0, "/home/ec2-user/tommo-proj/scripts")

import boto3
import pyarrow as pa
from pyiceberg.exceptions import CommitFailedException

from common import get_catalog, NAMESPACE, RAW_BUCKET, vcf_s3_key, parse_info, parse_gt_allele_count

BATCH_SIZE = 10000  # variants per batch (larger = fewer commits = fewer conflicts)


def stream_vcf_lines(s3_client, bucket: str, key: str):
    """Stream a gzipped VCF from S3 line by line, yielding decoded strings."""
    resp = s3_client.get_object(Bucket=bucket, Key=key)
    stream = gzip.GzipFile(fileobj=resp["Body"])
    buf = io.BufferedReader(stream, buffer_size=1 << 20)  # 1MB buffer
    for raw_line in buf:
        yield raw_line.decode("utf-8").rstrip("\n")


def _get_resume_pos(catalog, chrom: str) -> int:
    """Query max loaded position for a chromosome, or 0 if none."""
    import pyarrow.compute as pc
    vt = catalog.load_table(f"{NAMESPACE}.variants")
    rows = vt.scan(row_filter=f"chrom == '{chrom}'", selected_fields=("pos",)).to_arrow()
    if len(rows) == 0:
        return 0
    return pc.max(rows.column("pos")).as_py()


def process_chromosome(chrom: str, resume: bool = False):
    """Process a single chromosome VCF file."""
    s3_key = vcf_s3_key(chrom)
    print(f"=== Loading chr{chrom} ===")
    print(f"  S3: s3://{RAW_BUCKET}/{s3_key}")

    s3 = boto3.client("s3")
    catalog = get_catalog()

    resume_after_pos = 0
    if resume:
        resume_after_pos = _get_resume_pos(catalog, chrom)
        if resume_after_pos > 0:
            print(f"  RESUME: skipping positions <= {resume_after_pos:,}")
        else:
            print(f"  RESUME: no existing data, loading from start")

    var_table = catalog.load_table(f"{NAMESPACE}.variants")
    gt_table = catalog.load_table(f"{NAMESPACE}.genotypes")

    # Arrow schemas for batch construction
    var_schema = pa.schema([
        pa.field("chrom", pa.string(), nullable=False),
        pa.field("pos", pa.int64(), nullable=False),
        pa.field("variant_id", pa.string(), nullable=True),
        pa.field("ref", pa.string(), nullable=False),
        pa.field("alt", pa.string(), nullable=False),
        pa.field("variant_type", pa.string(), nullable=True),
        pa.field("ns", pa.int32(), nullable=True),
        pa.field("an", pa.int32(), nullable=True),
        pa.field("global_af", pa.float64(), nullable=True),
        pa.field("dp", pa.int32(), nullable=True),
        pa.field("is_multi_allelic", pa.bool_(), nullable=True),
        pa.field("non_ref_count", pa.int32(), nullable=True),
    ])
    gt_schema = pa.schema([
        pa.field("chrom", pa.string(), nullable=False),
        pa.field("pos", pa.int64(), nullable=False),
        pa.field("sample_id", pa.string(), nullable=False),
        pa.field("gt", pa.string(), nullable=False),
        pa.field("allele_count", pa.int32(), nullable=True),
    ])

    sample_ids = None
    var_batch = []
    gt_batch = []
    total_variants = 0
    total_genotypes = 0
    skipped = 0
    batch_count = 0
    t0 = time.time()
    last_report = t0

    for line in stream_vcf_lines(s3, RAW_BUCKET, s3_key):
        if line.startswith("##"):
            continue

        if line.startswith("#CHROM"):
            cols = line.split("\t")
            sample_ids = cols[9:]  # 2504 sample IDs
            print(f"  Samples in VCF: {len(sample_ids)}")
            continue

        # Data line
        fields = line.split("\t", 9)  # split only up to FORMAT+samples blob
        vcf_chrom = fields[0]
        pos = int(fields[1])

        # Resume: skip already-loaded positions
        if resume_after_pos > 0 and pos <= resume_after_pos:
            skipped += 1
            if skipped % 100000 == 0:
                print(f"  skipping... {skipped:,} variants so far")
            continue
        variant_id = fields[2] if fields[2] != "." else None
        ref = fields[3]
        alt = fields[4]
        info_str = fields[7]

        info = parse_info(info_str)
        af_str = info.get("AF")
        variant_type = info.get("VT")

        var_row = {
            "chrom": vcf_chrom,
            "pos": pos,
            "variant_id": variant_id,
            "ref": ref,
            "alt": alt,
            "variant_type": variant_type,
            "ns": int(info["NS"]) if "NS" in info else None,
            "an": int(info["AN"]) if "AN" in info else None,
            "global_af": float(af_str.split(",")[0]) if af_str else None,
            "dp": int(info["DP"]) if "DP" in info else None,
            "is_multi_allelic": "," in alt,
        }

        # Parse genotypes — the remaining part after FORMAT
        sample_data = fields[9].split("\t") if len(fields) > 9 else []
        non_ref_count = 0

        for i, gt_full in enumerate(sample_data):
            gt = gt_full.split(":")[0]  # GT is always first FORMAT field
            if gt == "0|0" or gt == "0/0":
                continue  # sparse: skip homozygous ref
            ac = parse_gt_allele_count(gt)
            gt_batch.append({
                "chrom": vcf_chrom,
                "pos": pos,
                "sample_id": sample_ids[i],
                "gt": gt,
                "allele_count": ac,
            })
            non_ref_count += 1

        var_row["non_ref_count"] = non_ref_count
        var_batch.append(var_row)
        total_variants += 1

        # Flush batch
        if len(var_batch) >= BATCH_SIZE:
            var_table, gt_table = _flush_batch(
                catalog, var_table, gt_table, var_batch, gt_batch, var_schema, gt_schema)
            total_genotypes += len(gt_batch)
            batch_count += 1
            gt_batch = []
            var_batch = []

            # Progress report every 30 seconds
            now = time.time()
            if now - last_report >= 30:
                elapsed = now - t0
                rate = total_variants / elapsed
                print(f"  [{elapsed:.0f}s] {total_variants:,} variants, "
                      f"{total_genotypes:,} genotypes, "
                      f"{rate:.0f} var/s, batch #{batch_count}")
                last_report = now

    # Final flush
    if var_batch:
        var_table, gt_table = _flush_batch(
            catalog, var_table, gt_table, var_batch, gt_batch, var_schema, gt_schema)
        total_genotypes += len(gt_batch)
        batch_count += 1

    elapsed = time.time() - t0
    print(f"\n=== chr{chrom} complete ===")
    if skipped:
        print(f"  Skipped:    {skipped:,} (resumed)")
    print(f"  Variants:   {total_variants:,}")
    print(f"  Genotypes:  {total_genotypes:,}")
    print(f"  Batches:    {batch_count}")
    print(f"  Time:       {elapsed:.0f}s ({elapsed/60:.1f} min)")
    if total_variants > 0:
        print(f"  Rate:       {total_variants/elapsed:.0f} variants/s")


def _append_with_retry(table, arrow_data, table_name: str, catalog, max_retries: int = 15):
    """Append data to Iceberg table with retry on commit conflicts.

    Uses exponential backoff with random jitter to handle concurrent writers.
    """
    import random
    for attempt in range(max_retries):
        try:
            table.append(arrow_data)
            return table  # return (potentially refreshed) table ref
        except CommitFailedException:
            if attempt == max_retries - 1:
                raise
            base_wait = min(2 ** attempt, 30)  # cap at 30s
            jitter = random.uniform(0, base_wait)
            wait = base_wait + jitter
            print(f"    Commit conflict on {table_name}, retry {attempt+1}/{max_retries} "
                  f"(wait {wait:.1f}s)...")
            time.sleep(wait)
            table = catalog.load_table(f"{NAMESPACE}.{table_name}")
    return table


def _flush_batch(catalog, var_table, gt_table, var_batch, gt_batch, var_schema, gt_schema):
    """Write variant + genotype batches to Iceberg with conflict retry."""
    var_arrow = pa.Table.from_pylist(var_batch, schema=var_schema)
    var_table = _append_with_retry(var_table, var_arrow, "variants", catalog)

    if gt_batch:
        gt_arrow = pa.Table.from_pylist(gt_batch, schema=gt_schema)
        gt_table = _append_with_retry(gt_table, gt_arrow, "genotypes", catalog)

    return var_table, gt_table


def main():
    parser = argparse.ArgumentParser(description="Load VCF chromosome into Iceberg")
    parser.add_argument("--chr", required=True, help="Chromosome (1-22, X, Y)")
    parser.add_argument("--resume", action="store_true",
                        help="Resume from last loaded position (skip already-loaded variants)")
    args = parser.parse_args()

    process_chromosome(args.chr, resume=args.resume)


if __name__ == "__main__":
    main()
