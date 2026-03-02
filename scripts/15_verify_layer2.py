#!/usr/bin/env python3.11
"""Verify chr22 data loaded correctly into Iceberg tables."""

import sys
sys.path.insert(0, "/home/ec2-user/tommo-proj/scripts")

import pyarrow.compute as pc

from common import get_catalog, NAMESPACE

EXPECTED_CHR22_VARIANTS = 1_103_547


def main():
    catalog = get_catalog()
    ok = True

    print("=== Layer 2 Verification (chr22) ===\n")

    # 1. Check samples table
    print("--- samples ---")
    samples = catalog.load_table(f"{NAMESPACE}.samples")
    samples_df = samples.scan().to_arrow()
    n_samples = len(samples_df)
    print(f"  Rows: {n_samples}")
    assert n_samples == 2504, f"Expected 2504, got {n_samples}"
    pops = pc.value_counts(samples_df.column("super_pop"))
    for i in range(len(pops)):
        entry = pops[i].as_py()
        print(f"    {entry['values']}: {entry['counts']}")
    print("  OK")

    # 2. Check phenotypes table
    print("\n--- phenotypes ---")
    pheno = catalog.load_table(f"{NAMESPACE}.phenotypes")
    pheno_df = pheno.scan().to_arrow()
    n_pheno = len(pheno_df)
    print(f"  Rows: {n_pheno}")
    assert n_pheno == 2504, f"Expected 2504, got {n_pheno}"
    diabetes_count = pc.sum(pheno_df.column("diabetes").cast("int32")).as_py()
    print(f"  Diabetes=true: {diabetes_count} ({100*diabetes_count/n_pheno:.1f}%)")
    hba1c_mean = pc.mean(pheno_df.column("hba1c")).as_py()
    print(f"  Mean HbA1c: {hba1c_mean:.2f}")
    print("  OK")

    # 3. Check variants (chr22)
    print("\n--- variants (chr22) ---")
    var_table = catalog.load_table(f"{NAMESPACE}.variants")
    chr22_vars = var_table.scan(
        row_filter=f"chrom == '22'",
    ).to_arrow()
    n_vars = len(chr22_vars)
    print(f"  Rows: {n_vars:,}")
    if n_vars != EXPECTED_CHR22_VARIANTS:
        print(f"  WARNING: Expected {EXPECTED_CHR22_VARIANTS:,}, got {n_vars:,}")
        ok = False
    else:
        print("  Count matches expected")

    # Spot-check first few variants
    sorted_vars = chr22_vars.sort_by("pos")
    print("  First 3 variants:")
    for i in range(min(3, len(sorted_vars))):
        row = {col: sorted_vars.column(col)[i].as_py() for col in sorted_vars.column_names}
        print(f"    pos={row['pos']}, ref={row['ref']}, alt={row['alt']}, "
              f"af={row['global_af']}, non_ref={row['non_ref_count']}")

    # 4. Check genotypes (chr22)
    print("\n--- genotypes (chr22) ---")
    gt_table = catalog.load_table(f"{NAMESPACE}.genotypes")
    chr22_gts = gt_table.scan(
        row_filter=f"chrom == '22'",
        selected_fields=("chrom", "pos", "allele_count"),
    ).to_arrow()
    n_gts = len(chr22_gts)
    print(f"  Rows: {n_gts:,}")

    # 5. AF spot-check: pick a common variant, compute AF from genotypes, compare with global_af
    print("\n--- AF spot-check ---")
    # Find a variant with reasonable AF
    common = chr22_vars.filter(
        pc.and_(
            pc.greater(chr22_vars.column("global_af"), 0.1),
            pc.less(chr22_vars.column("global_af"), 0.5),
        )
    ).sort_by("pos")

    if len(common) > 0:
        test_pos = common.column("pos")[0].as_py()
        test_af = common.column("global_af")[0].as_py()
        test_an = common.column("an")[0].as_py()

        # Get genotypes for this variant
        pos_gts = gt_table.scan(
            row_filter=f"chrom == '22' AND pos == {test_pos}",
        ).to_arrow()
        computed_ac = pc.sum(pos_gts.column("allele_count")).as_py() or 0
        computed_af = computed_ac / test_an if test_an else 0

        print(f"  Variant at pos {test_pos}:")
        print(f"    VCF AF:      {test_af:.6f}")
        print(f"    Computed AF:  {computed_af:.6f} (AC={computed_ac}, AN={test_an})")
        diff = abs(test_af - computed_af)
        print(f"    Difference:  {diff:.8f}")
        if diff > 0.001:
            print("    WARNING: AF mismatch > 0.001")
            ok = False
        else:
            print("    OK (within tolerance)")
    else:
        print("  No common variants found for spot-check")

    # 6. Population AF test: compute JPT AF on chr22
    print("\n--- Population AF test (JPT, chr22) ---")
    jpt_ids = set()
    for i in range(len(samples_df)):
        if samples_df.column("pop")[i].as_py() == "JPT":
            jpt_ids.add(samples_df.column("sample_id")[i].as_py())
    print(f"  JPT samples: {len(jpt_ids)}")

    if len(common) > 0:
        jpt_gts = gt_table.scan(
            row_filter=f"chrom == '22' AND pos == {test_pos}",
        ).to_arrow()
        jpt_ac = 0
        for i in range(len(jpt_gts)):
            if jpt_gts.column("sample_id")[i].as_py() in jpt_ids:
                ac = jpt_gts.column("allele_count")[i].as_py()
                if ac is not None:
                    jpt_ac += ac
        jpt_an = len(jpt_ids) * 2
        jpt_af = jpt_ac / jpt_an if jpt_an else 0
        print(f"  Variant at pos {test_pos}:")
        print(f"    JPT AF: {jpt_af:.6f} (AC={jpt_ac}, AN={jpt_an})")
        print(f"    Global AF: {test_af:.6f}")
        print("  OK (population AF computed successfully)")

    # 7. Phenotype-based filter test
    print("\n--- Phenotype-based AF test (diabetes vs controls, chr22) ---")
    case_ids = set()
    ctrl_ids = set()
    for i in range(len(pheno_df)):
        sid = pheno_df.column("sample_id")[i].as_py()
        if pheno_df.column("hba1c")[i].as_py() >= 8.6:
            case_ids.add(sid)
        else:
            ctrl_ids.add(sid)
    print(f"  Cases (HbA1c >= 8.6): {len(case_ids)}")
    print(f"  Controls:             {len(ctrl_ids)}")

    if len(common) > 0 and len(case_ids) > 0:
        case_ac = ctrl_ac = 0
        for i in range(len(jpt_gts)):
            sid = jpt_gts.column("sample_id")[i].as_py()
            ac = jpt_gts.column("allele_count")[i].as_py()
            if ac is None:
                continue
            if sid in case_ids:
                case_ac += ac
            elif sid in ctrl_ids:
                ctrl_ac += ac
        case_af = case_ac / (len(case_ids) * 2)
        ctrl_af = ctrl_ac / (len(ctrl_ids) * 2)
        print(f"  Variant at pos {test_pos}:")
        print(f"    Case AF:    {case_af:.6f} (AC={case_ac})")
        print(f"    Control AF: {ctrl_af:.6f} (AC={ctrl_ac})")
        print(f"    AF diff:    {case_af - ctrl_af:+.6f}")
        print("  OK (phenotype-based query works)")

    # Summary
    print(f"\n=== Verification {'PASSED' if ok else 'FAILED (see warnings above)'} ===")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
