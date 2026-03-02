#!/usr/bin/env python3.11
"""Load samples table from panel file and generate simulated phenotypes."""

import hashlib
import sys
sys.path.insert(0, "/home/ec2-user/tommo-proj/scripts")

import boto3
import pyarrow as pa

from common import get_catalog, NAMESPACE, RAW_BUCKET

PANEL_KEY = "raw/metadata/integrated_call_samples_v3.20130502.ALL.panel"


def load_panel() -> list[dict]:
    """Stream and parse the panel file from S3."""
    s3 = boto3.client("s3")
    resp = s3.get_object(Bucket=RAW_BUCKET, Key=PANEL_KEY)
    body = resp["Body"].read().decode("utf-8")

    rows = []
    for i, line in enumerate(body.strip().split("\n")):
        if i == 0:
            continue  # header
        parts = line.split("\t")
        rows.append({
            "sample_id": parts[0],
            "pop": parts[1],
            "super_pop": parts[2],
            "gender": parts[3],
        })
    return rows


def seed_for_sample(sample_id: str) -> int:
    """Deterministic seed from sample_id for reproducible simulation."""
    return int(hashlib.sha256(sample_id.encode()).hexdigest()[:8], 16)


def generate_phenotypes(samples: list[dict]) -> list[dict]:
    """Generate simulated phenotype data with reproducible seeds."""
    import random

    rows = []
    for s in samples:
        rng = random.Random(seed_for_sample(s["sample_id"]))

        hba1c = rng.gauss(5.5, 1.0)
        hba1c = max(4.0, min(14.0, hba1c))

        bmi = rng.gauss(24.0, 4.0)
        bmi = max(15.0, min(50.0, bmi))

        age = rng.randint(20, 80)

        rows.append({
            "sample_id": s["sample_id"],
            "hba1c": round(hba1c, 2),
            "diabetes": hba1c >= 6.5,
            "bmi": round(bmi, 2),
            "age": age,
        })
    return rows


def main():
    print("=== Loading samples + phenotypes ===")

    # Parse panel
    print("Reading panel file from S3...")
    samples = load_panel()
    print(f"  Parsed {len(samples)} samples")

    # Load into catalog
    catalog = get_catalog()

    # --- samples table ---
    print("\nWriting samples table...")
    samples_table = catalog.load_table(f"{NAMESPACE}.samples")
    samples_arrow = pa.Table.from_pylist(samples, schema=pa.schema([
        pa.field("sample_id", pa.string(), nullable=False),
        pa.field("pop", pa.string(), nullable=False),
        pa.field("super_pop", pa.string(), nullable=False),
        pa.field("gender", pa.string(), nullable=False),
    ]))
    samples_table.append(samples_arrow)
    print(f"  Wrote {len(samples)} rows to genomics.samples")

    # --- phenotypes table ---
    print("\nGenerating simulated phenotypes...")
    pheno_rows = generate_phenotypes(samples)
    diabetes_count = sum(1 for r in pheno_rows if r["diabetes"])
    print(f"  {diabetes_count}/{len(pheno_rows)} diabetes=true "
          f"({100*diabetes_count/len(pheno_rows):.1f}%)")

    print("Writing phenotypes table...")
    pheno_table = catalog.load_table(f"{NAMESPACE}.phenotypes")
    pheno_arrow = pa.Table.from_pylist(pheno_rows, schema=pa.schema([
        pa.field("sample_id", pa.string(), nullable=False),
        pa.field("hba1c", pa.float64(), nullable=False),
        pa.field("diabetes", pa.bool_(), nullable=False),
        pa.field("bmi", pa.float64(), nullable=False),
        pa.field("age", pa.int32(), nullable=False),
    ]))
    pheno_table.append(pheno_arrow)
    print(f"  Wrote {len(pheno_rows)} rows to genomics.phenotypes")

    # Summary stats
    print("\n=== Summary ===")
    pops = {}
    for s in samples:
        pops[s["super_pop"]] = pops.get(s["super_pop"], 0) + 1
    for sp, n in sorted(pops.items()):
        print(f"  {sp}: {n}")
    print(f"\n  Diabetes prevalence: {100*diabetes_count/len(pheno_rows):.1f}%")
    print(f"  Mean HbA1c: {sum(r['hba1c'] for r in pheno_rows)/len(pheno_rows):.2f}")
    print(f"  Mean BMI:   {sum(r['bmi'] for r in pheno_rows)/len(pheno_rows):.2f}")
    print(f"  Mean Age:   {sum(r['age'] for r in pheno_rows)/len(pheno_rows):.1f}")

    print("\n=== Done ===")


if __name__ == "__main__":
    main()
