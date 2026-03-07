"""SQL query templates for Athena.

All parameters are validated before formatting (see lambda_function.py):
  - chrom: must be in {1-22, X, Y}
  - pos: must be integer 1-300M
  - af_min/af_max: must be float 0-1
  - limit: must be integer 1-10000
  - phenotype conditions: built from whitelisted column names + validated numbers
"""

VARIANT_LOOKUP_SQL = """
SELECT chrom, pos, variant_id, ref, alt, variant_type,
       global_af, an, non_ref_count
FROM variants
WHERE chrom = '{chrom}' AND pos = {pos}
"""

VARIANT_SEARCH_SQL = """
SELECT chrom, pos, variant_id, ref, alt, global_af
FROM variants
WHERE chrom = '{chrom}'
  AND global_af BETWEEN {af_min} AND {af_max}
ORDER BY global_af DESC
LIMIT {limit}
"""

POPULATION_AF_SQL = """
SELECT s.super_pop,
       COUNT(DISTINCT g.sample_id) AS n_samples,
       SUM(g.allele_count) AS ac,
       CAST(SUM(g.allele_count) AS DOUBLE) / (COUNT(DISTINCT g.sample_id) * 2) AS af
FROM genotypes g
JOIN samples s ON g.sample_id = s.sample_id
WHERE g.chrom = '{chrom}' AND g.pos = {pos}
GROUP BY s.super_pop
ORDER BY s.super_pop
"""


def build_phenotype_af_sql(chrom, pos, conditions, case_label):
    """Build phenotype AF SQL with custom case/control grouping.

    Args:
        chrom: validated chromosome string
        pos: validated position integer
        conditions: list of SQL condition strings (already validated)
        case_label: human-readable label for the case group
    """
    condition_sql = " AND ".join(conditions)
    return f"""
SELECT
    CASE WHEN {condition_sql} THEN '{case_label}' ELSE 'Control' END AS cohort,
    COUNT(DISTINCT g.sample_id) AS n_samples,
    SUM(g.allele_count) AS ac,
    CAST(SUM(g.allele_count) AS DOUBLE) / (COUNT(DISTINCT g.sample_id) * 2) AS af
FROM genotypes g
JOIN phenotypes p ON g.sample_id = p.sample_id
WHERE g.chrom = '{chrom}' AND g.pos = {pos}
GROUP BY CASE WHEN {condition_sql} THEN '{case_label}' ELSE 'Control' END
"""
