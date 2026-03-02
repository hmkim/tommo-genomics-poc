"""Shared utilities for Layer 2 Iceberg ETL scripts."""

from pyiceberg.catalog import load_catalog

REGION = "ap-northeast-1"
ACCOUNT_ID = "664263524008"
TABLE_BUCKET_NAME = "tommo-poc-iceberg"
TABLE_BUCKET_ARN = f"arn:aws:s3tables:{REGION}:{ACCOUNT_ID}:bucket/{TABLE_BUCKET_NAME}"
NAMESPACE = "genomics"
RAW_BUCKET = "tommo-poc-nrt"

# VCF file naming patterns
VCF_PATTERN = "ALL.chr{chr}.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz"
VCF_PATTERN_X = "ALL.chrX.phase3_shapeit2_mvncall_integrated_v1b.20130502.genotypes.vcf.gz"
VCF_PATTERN_Y = "ALL.chrY.phase3_integrated_v1b.20130502.genotypes.vcf.gz"

# All chromosome labels in load order
ALL_CHROMOSOMES = [str(i) for i in range(1, 23)] + ["X", "Y"]


def get_catalog():
    """Get PyIceberg catalog connected to S3 Tables."""
    return load_catalog("s3tables", **{
        "type": "rest",
        "uri": f"https://s3tables.{REGION}.amazonaws.com/iceberg",
        "warehouse": TABLE_BUCKET_ARN,
        "rest.sigv4-enabled": "true",
        "rest.signing-name": "s3tables",
        "rest.signing-region": REGION,
    })


def vcf_s3_key(chrom: str) -> str:
    """Return the S3 key for a given chromosome's VCF file."""
    if chrom == "X":
        return f"raw/vcf/{VCF_PATTERN_X}"
    elif chrom == "Y":
        return f"raw/vcf/{VCF_PATTERN_Y}"
    else:
        return f"raw/vcf/{VCF_PATTERN.format(chr=chrom)}"


def parse_info(info_str: str) -> dict:
    """Parse VCF INFO column into a dict."""
    result = {}
    for field in info_str.split(";"):
        if "=" in field:
            k, v = field.split("=", 1)
            result[k] = v
        else:
            result[field] = True
    return result


def parse_gt_allele_count(gt: str) -> int | None:
    """Count alt alleles in a GT string. Returns None for missing data."""
    if "." in gt:
        return None
    sep = "|" if "|" in gt else "/"
    alleles = gt.split(sep)
    return sum(1 for a in alleles if a != "0")
