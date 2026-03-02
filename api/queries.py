"""SQL query templates for the ToMMO genomics API.

Catalog and database are set via QueryExecutionContext in athena_client.py.

Actual schema (from 12_create_iceberg_tables.py):
  variants: chrom, pos, variant_id, ref, alt, variant_type, ns, an, global_af, dp, is_multi_allelic, non_ref_count
  genotypes: chrom, pos, sample_id, gt, allele_count
  samples: sample_id, pop, super_pop, gender
  phenotypes: sample_id, hba1c, diabetes, bmi, age
"""

VARIANT_LOOKUP = """
SELECT chrom, pos, variant_id, ref, alt, variant_type, global_af, an, non_ref_count
FROM variants
WHERE chrom = '{chrom}' AND pos = {pos}
"""

VARIANT_SEARCH = """
SELECT chrom, pos, variant_id, ref, alt, global_af, an, non_ref_count
FROM variants
WHERE chrom = '{chrom}'
  AND global_af >= {af_min} AND global_af <= {af_max}
ORDER BY pos
LIMIT {limit}
"""

POPULATION_AF = """
SELECT
    s.super_pop,
    COUNT(DISTINCT g.sample_id) AS n_samples,
    SUM(g.allele_count) AS ac,
    CAST(SUM(g.allele_count) AS DOUBLE) / (COUNT(DISTINCT g.sample_id) * 2) AS af
FROM genotypes g
JOIN samples s ON g.sample_id = s.sample_id
WHERE g.chrom = '{chrom}' AND g.pos = {pos}
GROUP BY s.super_pop
ORDER BY s.super_pop
"""

PHENOTYPE_AF = """
SELECT
    CASE WHEN p.diabetes THEN 'Diabetes' ELSE 'Control' END AS cohort,
    COUNT(DISTINCT g.sample_id) AS n_samples,
    SUM(g.allele_count) AS ac,
    CAST(SUM(g.allele_count) AS DOUBLE) / (COUNT(DISTINCT g.sample_id) * 2) AS af
FROM genotypes g
JOIN phenotypes p ON g.sample_id = p.sample_id
WHERE g.chrom = '{chrom}' AND g.pos = {pos}
GROUP BY p.diabetes
ORDER BY cohort
"""
