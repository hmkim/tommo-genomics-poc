# Data Optimization for Phenotype-Stratified Queries

How the data model and S3 Tables (Iceberg) storage are optimized to support custom phenotype case/control allele frequency comparisons with low latency and minimal cost.

---

## Query Pattern

A phenotype-stratified query answers: *"What is the allele frequency of variant X in a case group (e.g., diabetic, obese) vs all others?"*

```sql
SELECT
    CASE WHEN p.diabetes = true AND p.bmi >= 30.0
         THEN 'Case(diabetes=true, bmi>=30.0)'
         ELSE 'Control'
    END AS cohort,
    COUNT(DISTINCT g.sample_id) AS n_samples,
    SUM(g.allele_count) AS ac,
    CAST(SUM(g.allele_count) AS DOUBLE) / (COUNT(DISTINCT g.sample_id) * 2) AS af
FROM genotypes g
JOIN phenotypes p ON g.sample_id = p.sample_id
WHERE g.chrom = '22' AND g.pos = 16058766
GROUP BY CASE WHEN p.diabetes = true AND p.bmi >= 30.0
              THEN 'Case(diabetes=true, bmi>=30.0)'
              ELSE 'Control'
         END
```

This query touches **3 key optimizations**: partition pruning, sparse storage, and small-table broadcast join.

---

## Table Design: 4-Table Star Schema

```
                 ┌──────────────┐
                 │   variants   │  89.6M rows, ~1 GB
                 │ (chrom, pos) │  Partitioned by chrom
                 └──────────────┘
                        │
                   1 variant : N genotypes
                        │
                        v
┌───────────┐    ┌──────────────┐    ┌──────────────┐
│  samples  │◄───│  genotypes   │───►│ phenotypes   │
│  2,504    │    │  ~16B rows   │    │  2,504       │
│           │    │  ~26 GB      │    │              │
│ sample_id │    │ (chrom, pos, │    │ sample_id    │
│ pop       │    │  sample_id)  │    │ hba1c        │
│ super_pop │    │ Partitioned  │    │ diabetes     │
│ gender    │    │  by chrom    │    │ bmi          │
└───────────┘    └──────────────┘    │ age          │
                                     └──────────────┘
```

**Why separate tables instead of a single denormalized table?**

| Approach | Storage | Flexibility |
|----------|---------|-------------|
| Denormalized (genotypes + phenotypes in one table) | ~26 GB × 2 (duplicate phenotype columns per genotype row) | Any schema change requires rewriting ~16B rows |
| **Normalized (JOIN at query time)** | **26 GB + 0.001 GB** | **Add/change phenotype columns without touching genotypes** |

The phenotypes table is only 2,504 rows (~50 KB). Adding new phenotype columns (e.g., smoking status, blood pressure) requires only updating this tiny table — no need to rewrite the 26 GB genotypes table.

---

## Optimization 1: Partition Pruning on `chrom`

Both `variants` and `genotypes` tables are partitioned by chromosome using Iceberg identity partitioning.

```
genotypes table (26 GB total)
├── chrom=1/    (1.4 GB, 856M rows)
├── chrom=2/    (1.3 GB, 905M rows)
├── ...
├── chrom=22/   (236 MB, 149M rows)
├── chrom=X/    (6.5 GB, 4.3B rows)
└── chrom=Y/    (120 MB, 76M rows)
```

When the query specifies `WHERE g.chrom = '22'`:

```
EXPLAIN output (simplified):
  - TableScan: genotypes
    - Partition filter: chrom = '22'
    - Files scanned: 3-4 (of 86 total)
    - Data scanned: 236 MB (of 26 GB total)
    → 99% of data skipped
```

**Impact**: A point query on chr22 scans **236 MB** instead of 26 GB. This is why chr22 queries (~3s) and chr1 queries (~3.5s) have similar performance despite chr1 being 6x larger — Iceberg metadata tells Athena exactly which files to read.

### How Iceberg Partition Pruning Works

```
Query: WHERE chrom = '22' AND pos = 16058766
                    │
                    v
         Iceberg manifest list
         (lists all manifest files)
                    │
                    v
         Manifest file filtering
         ┌─ manifest-1: chrom=1  → SKIP
         ├─ manifest-2: chrom=2  → SKIP
         ├─ ...
         ├─ manifest-22: chrom=22 → READ
         │   ├─ file-a.parquet (pos range: 16000000-17000000) → READ
         │   ├─ file-b.parquet (pos range: 20000000-21000000) → SKIP (min/max)
         │   └─ file-c.parquet (pos range: 50000000-51200000) → SKIP (min/max)
         └─ manifest-23: chrom=X → SKIP
```

Two-level filtering:
1. **Partition pruning**: Iceberg metadata eliminates all non-matching partitions without reading any data files
2. **Min/max column statistics**: Within the matching partition, Athena uses Parquet column statistics to skip files where `pos` range doesn't overlap with the target position

---

## Optimization 2: Sparse Tall Format (0|0 Exclusion)

The genotypes table stores only **non-reference** genotypes. Homozygous reference calls (0|0) are excluded.

### Storage Impact

| Format | Rows | Estimated Size |
|--------|------|----------------|
| Dense (all genotypes) | 89.6M variants × 2,504 samples = **224B rows** | ~300 GB |
| **Sparse (non-ref only)** | **~16B rows** | **~26 GB** |

**93% reduction** in storage and scan volume.

### Why This Works for AF Calculation

Allele frequency = (alt allele count) / (total alleles genotyped)

```
For a specific variant at chr22:16058766:
  - Total samples: 2,504 → AN (allele number) = 5,008
  - Non-ref genotypes stored: ~1,189 samples
  - 0|0 genotypes (excluded): ~1,315 samples → contribute 0 to alt count

  AF = SUM(allele_count from non-ref) / AN
     = SUM(allele_count from non-ref) / 5,008
```

Since 0|0 samples contribute zero to `SUM(allele_count)`, excluding them does not change the numerator. The denominator (AN) comes from the `variants` table, not from counting genotype rows.

For **phenotype-stratified** queries, the JOIN with phenotypes works the same way — the query only needs to process the ~1,189 non-ref genotype rows per variant position, not all 2,504.

```
Phenotype query data flow for chr22:16058766:

  genotypes (chrom='22', pos=16058766)
  → ~1,189 rows (non-ref samples only)
       │
       JOIN phenotypes (2,504 rows, ~50 KB)
       │
       → ~1,189 joined rows
       │
       GROUP BY CASE WHEN diabetes=true THEN 'Case' ELSE 'Control'
       │
       → 2 result rows: Case(n=190, af=0.584), Control(n=999, af=0.561)
```

---

## Optimization 3: Small-Table Broadcast JOIN

The phenotype-stratified query joins `genotypes` (large) with `phenotypes` (small):

```sql
FROM genotypes g
JOIN phenotypes p ON g.sample_id = p.sample_id
WHERE g.chrom = '22' AND g.pos = 16058766
```

### Why This JOIN is Efficient

| Table | Rows in JOIN | Size in Memory |
|-------|-------------|----------------|
| genotypes (after partition + position filter) | ~1,189 | ~50 KB |
| phenotypes | 2,504 | ~50 KB |

Both sides are tiny after filtering. Athena's query engine (Trino-based) handles this as:

1. **Scan genotypes**: Partition pruning (chrom=22) + row filtering (pos=16058766) → ~1,189 rows
2. **Load phenotypes**: Full table scan of 2,504 rows (~50 KB) — loaded into memory as a hash table
3. **Hash JOIN**: O(1) lookup per genotype row → ~1,189 hash lookups
4. **Aggregate**: GROUP BY cohort → 2 output rows

Total data scanned: **~0.6 MB** (genotypes partition metadata + matched rows + full phenotypes table).

```
Cost: $0.00005 per query (Athena 10 MB minimum billing)
```

---

## Optimization 4: S3 Tables Auto-Compaction

The ETL loaded data in 10,000+ batch appends (per-VCF-line batches). Without compaction, this would create thousands of small files, causing:
- Slow metadata parsing
- Excessive S3 LIST/GET requests
- Poor scan performance

**S3 Tables automatically compacts** these into optimally-sized files:

| Table | Before (appends) | After (compacted) | Avg File Size |
|-------|------------------|--------------------|---------------|
| variants | ~10,000 files | **57 files** | 17 MB |
| genotypes | ~10,000 files | **86 files** | 318 MB |

This happens transparently via S3 Tables managed maintenance — no `OPTIMIZE` or `VACUUM` needed.

### Compaction Impact on Query Performance

| Scenario | Small Files (uncompacted) | Compacted |
|----------|--------------------------|-----------|
| File open overhead | 10,000 × S3 GET | 3-4 × S3 GET |
| Metadata parsing | seconds | milliseconds |
| Partition pruning | scan all manifests | scan few manifests |
| **Point query time** | **10-30s (estimated)** | **3-5s (measured)** |

S3 Tables also manages **snapshot expiration** (~10K snapshots per table auto-expired), preventing metadata bloat from accumulating over time.

---

## Optimization 5: Flexible Phenotype Criteria Without Schema Changes

The API supports arbitrary phenotype combinations via query parameters:

```
/af/phenotype/{chrom}/{pos}?diabetes=true&bmi_min=30&age_min=60
```

This translates to a dynamically built SQL `CASE WHEN` clause:

```sql
CASE WHEN p.diabetes = true AND p.bmi >= 30.0 AND p.age >= 60.0
     THEN 'Case(diabetes=true, bmi>=30.0, age>=60.0)'
     ELSE 'Control'
END
```

**Why this is efficient**:
- The phenotype filter is applied **after** the JOIN, not before — it doesn't change which data files are scanned
- Adding new phenotype criteria (e.g., `hba1c_min=8.6`) only changes the SQL WHERE clause
- The underlying Iceberg table structure remains untouched
- **Same data scan cost ($0.00005) regardless of phenotype complexity**

```
All of these queries scan the same ~0.6 MB:
  ?diabetes=true                          → 0.6 MB, $0.00005
  ?diabetes=true&bmi_min=30               → 0.6 MB, $0.00005
  ?diabetes=true&bmi_min=30&age_min=60    → 0.6 MB, $0.00005
  ?hba1c_min=5.7&hba1c_max=6.4           → 0.6 MB, $0.00005
```

---

## End-to-End Data Flow Summary

```
API request: /af/phenotype/22/16058766?diabetes=true&bmi_min=30
                    │
                    v
            ┌── Input Validation ──┐
            │ chrom: "22" ✓        │
            │ pos: 16058766 ✓      │
            │ diabetes: bool ✓     │
            │ bmi_min: float ✓     │
            └──────────┬───────────┘
                       │
                       v
            ┌── SQL Generation ────┐
            │ build_phenotype_af() │
            │ Validated params     │
            │ → SQL string         │
            └──────────┬───────────┘
                       │
                       v
            ┌── Athena Execution ──────────────────────────┐
            │                                              │
            │  1. Partition pruning: chrom='22'             │
            │     26 GB → 236 MB (99% skipped)             │
            │                                              │
            │  2. Row filter: pos=16058766                  │
            │     236 MB → ~50 KB (~1,189 genotype rows)   │
            │     (Parquet min/max stats skip most files)   │
            │                                              │
            │  3. JOIN phenotypes (2,504 rows, ~50 KB)      │
            │     Hash join in memory                       │
            │                                              │
            │  4. CASE WHEN diabetes=true AND bmi>=30.0     │
            │     GROUP BY cohort → 2 rows                  │
            │                                              │
            │  Total scan: ~0.6 MB                          │
            │  Cost: $0.00005                               │
            │  Time: 3-5 seconds                            │
            └──────────────────────────┬───────────────────┘
                                       │
                                       v
            ┌── CloudFront Cache ──────┐
            │ Cache key: path + params │
            │ TTL: 3600s               │
            │ Next hit: ~20ms          │
            └──────────────────────────┘
```

---

## Cost & Performance Summary

| Metric | Value |
|--------|-------|
| Storage (genotypes) | 26 GB (93% reduced from dense format) |
| Storage (phenotypes) | ~50 KB (2,504 rows) |
| Data scanned per phenotype query | ~0.6 MB |
| Athena cost per query | $0.00005 (10 MB minimum) |
| Query latency (uncached) | 3-5 seconds |
| Query latency (cached) | ~20 ms |
| Phenotype criteria combinations | Unlimited (no schema change needed) |
| Monthly cost (1K queries/day) | ~$1.50 (Athena) + $0.69 (storage) |
