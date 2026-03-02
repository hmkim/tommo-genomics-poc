#!/usr/bin/env python3.11
"""Final verification: check all chromosomes loaded, compute summary stats."""

import sys
sys.path.insert(0, "/home/ec2-user/tommo-proj/scripts")

import pyarrow.compute as pc

from common import get_catalog, NAMESPACE, ALL_CHROMOSOMES


def main():
    catalog = get_catalog()

    print("=== Layer 2 Final Verification ===\n")

    # 1. Samples + Phenotypes
    samples = catalog.load_table(f"{NAMESPACE}.samples").scan().to_arrow()
    pheno = catalog.load_table(f"{NAMESPACE}.phenotypes").scan().to_arrow()
    print(f"Samples:    {len(samples):,}")
    print(f"Phenotypes: {len(pheno):,}")

    # 2. Per-chromosome variant counts
    print("\n--- Per-chromosome variant counts ---")
    var_table = catalog.load_table(f"{NAMESPACE}.variants")
    gt_table = catalog.load_table(f"{NAMESPACE}.genotypes")

    total_vars = 0
    total_gts = 0
    chrom_stats = []

    for chrom in ALL_CHROMOSOMES:
        chr_vars = var_table.scan(
            row_filter=f"chrom == '{chrom}'",
            selected_fields=("chrom",),
        ).to_arrow()
        n_vars = len(chr_vars)

        chr_gts = gt_table.scan(
            row_filter=f"chrom == '{chrom}'",
            selected_fields=("chrom",),
        ).to_arrow()
        n_gts = len(chr_gts)

        total_vars += n_vars
        total_gts += n_gts
        chrom_stats.append((chrom, n_vars, n_gts))
        print(f"  chr{chrom:>2s}: {n_vars:>10,} variants, {n_gts:>13,} genotypes")

    print(f"\n  TOTAL: {total_vars:>10,} variants, {total_gts:>13,} genotypes")

    # 3. Cross-population AF check on chr22
    print("\n--- Cross-population AF spot-check (chr22) ---")
    chr22_vars = var_table.scan(
        row_filter="chrom == '22'",
    ).to_arrow()

    # Pick a variant with moderate AF
    moderate = chr22_vars.filter(
        pc.and_(
            pc.greater(chr22_vars.column("global_af"), 0.2),
            pc.less(chr22_vars.column("global_af"), 0.3),
        )
    ).sort_by("pos")

    if len(moderate) > 0:
        test_pos = moderate.column("pos")[0].as_py()
        test_global_af = moderate.column("global_af")[0].as_py()
        test_an = moderate.column("an")[0].as_py()

        pos_gts = gt_table.scan(
            row_filter=f"chrom == '22' AND pos == {test_pos}",
        ).to_arrow()

        # Per super_pop AF
        pop_lookup = {}
        for i in range(len(samples)):
            pop_lookup[samples.column("sample_id")[i].as_py()] = \
                samples.column("super_pop")[i].as_py()

        pop_ac = {}
        pop_n = {}
        for sp in ["AFR", "AMR", "EAS", "EUR", "SAS"]:
            pop_ac[sp] = 0
            pop_n[sp] = sum(1 for v in pop_lookup.values() if v == sp)

        for i in range(len(pos_gts)):
            sid = pos_gts.column("sample_id")[i].as_py()
            ac = pos_gts.column("allele_count")[i].as_py()
            sp = pop_lookup.get(sid)
            if sp and ac is not None:
                pop_ac[sp] += ac

        print(f"  Variant at pos {test_pos} (global AF={test_global_af:.4f}):")
        for sp in ["AFR", "AMR", "EAS", "EUR", "SAS"]:
            an = pop_n[sp] * 2
            af = pop_ac[sp] / an if an else 0
            print(f"    {sp}: AF={af:.4f} (AC={pop_ac[sp]}, AN={an})")

    # 4. Missing chromosomes
    missing = [c for c, n, _ in chrom_stats if n == 0]
    if missing:
        print(f"\n  WARNING: Missing data for chromosomes: {missing}")
    else:
        print("\n  All 24 chromosomes have data.")

    # Summary
    print(f"\n=== Final Summary ===")
    print(f"  Samples:    {len(samples):,}")
    print(f"  Phenotypes: {len(pheno):,}")
    print(f"  Variants:   {total_vars:,}")
    print(f"  Genotypes:  {total_gts:,}")
    print(f"  Missing:    {len(missing)} chromosomes")
    if not missing:
        print(f"\n  Layer 2 COMPLETE")
    else:
        print(f"\n  Layer 2 INCOMPLETE — {len(missing)} chromosomes missing")


if __name__ == "__main__":
    main()
