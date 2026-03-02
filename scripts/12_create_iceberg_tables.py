#!/usr/bin/env python3.11
"""Create the 4 Iceberg tables in the S3 Tables catalog."""

import sys
sys.path.insert(0, "/home/ec2-user/tommo-proj/scripts")

from pyiceberg.schema import Schema
from pyiceberg.types import (
    NestedField, StringType, LongType, IntegerType, DoubleType, BooleanType,
)
from pyiceberg.partitioning import PartitionSpec, PartitionField
from pyiceberg.transforms import IdentityTransform

from common import get_catalog, NAMESPACE

VARIANTS_SCHEMA = Schema(
    NestedField(1, "chrom", StringType(), required=True),
    NestedField(2, "pos", LongType(), required=True),
    NestedField(3, "variant_id", StringType(), required=False),
    NestedField(4, "ref", StringType(), required=True),
    NestedField(5, "alt", StringType(), required=True),
    NestedField(6, "variant_type", StringType(), required=False),
    NestedField(7, "ns", IntegerType(), required=False),
    NestedField(8, "an", IntegerType(), required=False),
    NestedField(9, "global_af", DoubleType(), required=False),
    NestedField(10, "dp", IntegerType(), required=False),
    NestedField(11, "is_multi_allelic", BooleanType(), required=False),
    NestedField(12, "non_ref_count", IntegerType(), required=False),
)

VARIANTS_PARTITION = PartitionSpec(
    PartitionField(source_id=1, field_id=1000, transform=IdentityTransform(), name="chrom"),
)

GENOTYPES_SCHEMA = Schema(
    NestedField(1, "chrom", StringType(), required=True),
    NestedField(2, "pos", LongType(), required=True),
    NestedField(3, "sample_id", StringType(), required=True),
    NestedField(4, "gt", StringType(), required=True),
    NestedField(5, "allele_count", IntegerType(), required=False),
)

GENOTYPES_PARTITION = PartitionSpec(
    PartitionField(source_id=1, field_id=1000, transform=IdentityTransform(), name="chrom"),
)

SAMPLES_SCHEMA = Schema(
    NestedField(1, "sample_id", StringType(), required=True),
    NestedField(2, "pop", StringType(), required=True),
    NestedField(3, "super_pop", StringType(), required=True),
    NestedField(4, "gender", StringType(), required=True),
)

PHENOTYPES_SCHEMA = Schema(
    NestedField(1, "sample_id", StringType(), required=True),
    NestedField(2, "hba1c", DoubleType(), required=True),
    NestedField(3, "diabetes", BooleanType(), required=True),
    NestedField(4, "bmi", DoubleType(), required=True),
    NestedField(5, "age", IntegerType(), required=True),
)


def main():
    catalog = get_catalog()
    ns = (NAMESPACE,)

    tables = {
        "variants": (VARIANTS_SCHEMA, VARIANTS_PARTITION),
        "genotypes": (GENOTYPES_SCHEMA, GENOTYPES_PARTITION),
        "samples": (SAMPLES_SCHEMA, None),
        "phenotypes": (PHENOTYPES_SCHEMA, None),
    }

    for name, (schema, partition_spec) in tables.items():
        fqn = f"{NAMESPACE}.{name}"
        print(f"Creating table: {fqn} ... ", end="", flush=True)
        try:
            kwargs = {"identifier": fqn, "schema": schema}
            if partition_spec:
                kwargs["partition_spec"] = partition_spec
            catalog.create_table(**kwargs)
            print("OK")
        except Exception as e:
            if "already exists" in str(e).lower() or "AlreadyExists" in str(e):
                print("already exists, skipping")
            else:
                print(f"FAILED: {e}")
                raise

    print("\nListing tables:")
    for t in catalog.list_tables(ns):
        table = catalog.load_table(f"{t[0]}.{t[1]}")
        print(f"  {t[0]}.{t[1]} — {len(table.schema().fields)} columns")

    print("\nAll tables ready.")


if __name__ == "__main__":
    main()
