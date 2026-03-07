# ToMMO PoC — Progress Tracker

**Bucket**: `s3://tommo-poc-nrt`
**Region**: `ap-northeast-1`
**Source**: 1000 Genomes Phase 3 (`ftp-trace.ncbi.nih.gov`)
**Completed**: 2026-02-27
**Total size**: 17.4 GB (54 objects)

## Upload Checklist

| Chr | VCF | TBI | VCF Size | S3 URI |
|-----|-----|-----|----------|--------|
| chr1 | [x] | [x] | 1.22 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr1.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr2 | [x] | [x] | 1.31 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr2.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr3 | [x] | [x] | 1.11 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr3.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr4 | [x] | [x] | 1.12 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr4.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr5 | [x] | [x] | 0.99 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr5.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr6 | [x] | [x] | 1.00 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr6.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr7 | [x] | [x] | 0.91 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr7.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr8 | [x] | [x] | 0.86 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr8.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr9 | [x] | [x] | 0.67 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr9.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr10 | [x] | [x] | 0.77 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr10.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr11 | [x] | [x] | 0.77 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr11.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr12 | [x] | [x] | 0.74 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr12.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr13 | [x] | [x] | 0.56 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr13.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr14 | [x] | [x] | 0.51 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr14.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr15 | [x] | [x] | 0.46 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr15.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr16 | [x] | [x] | 0.50 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr16.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr17 | [x] | [x] | 0.43 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr17.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr18 | [x] | [x] | 0.44 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr18.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr19 | [x] | [x] | 0.36 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr19.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr20 | [x] | [x] | 0.34 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr20.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr21 | [x] | [x] | 0.22 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr21.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chr22 | [x] | [x] | 0.21 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chr22.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz` |
| chrX | [x] | [x] | 1.92 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chrX.phase3_shapeit2_mvncall_integrated_v1b.20130502.genotypes.vcf.gz` |
| chrY | [x] | [x] | 0.01 GB | `s3://tommo-poc-nrt/raw/vcf/ALL.chrY.phase3_integrated_v1b.20130502.genotypes.vcf.gz` |

## Metadata

| File | S3 URI | Status |
|------|--------|--------|
| Sample panel | `s3://tommo-poc-nrt/raw/metadata/integrated_call_samples_v3.20130502.ALL.panel` | [x] done |
| PED file | `s3://tommo-poc-nrt/raw/metadata/integrated_call_samples.20130502.ALL.ped` | [x] done |
| README (callset) | `s3://tommo-poc-nrt/raw/metadata/README_phase3_callset_20150220` | [x] done |
| README (known issues) | `s3://tommo-poc-nrt/raw/metadata/README_known_issues_20150813` | [x] done |
| README (chrY) | `s3://tommo-poc-nrt/raw/metadata/README_phase3_chrY_calls_20141104` | [x] done |
| README (VCF info) | `s3://tommo-poc-nrt/raw/metadata/README_vcf_info_annotation.20141104` | [x] done |

## Verification

- [x] All 24 VCF files present
- [x] All 24 TBI files present
- [x] chr22 header valid (`##fileformat=VCFv4.1`)
- [x] Total data volume: 17.4 GB (54 objects)

---

## Layer 2: Iceberg Tables on S3 Tables

**Table Bucket**: `tommo-poc-iceberg` (S3 Tables, ap-northeast-1)
**Table Bucket ARN**: `arn:aws:s3tables:ap-northeast-1:664263524008:bucket/tommo-poc-iceberg`
**Namespace**: `genomics`
**Format**: Sparse tall format (0|0 excluded from genotypes)
**Started**: 2026-02-28

### Infrastructure
- [x] Python 3.11 + PyIceberg 0.11.0 installed
- [x] S3 Table Bucket created
- [x] Namespace `genomics` created
- [x] Lake Formation + Glue integration (s3tablescatalog)
- [x] 4 Iceberg tables created (variants, genotypes, samples, phenotypes)

### Data Loading
- [x] samples: 2,504 rows (from panel file)
- [x] phenotypes: 2,504 rows (simulated, 15.5% diabetes)
- [x] chr22 loaded: 1,103,547 variants, 149,485,602 genotypes (19 min)
- [x] All 24 chromosomes loaded — **89,581,204 variants, 15,969,444,522 genotypes**
- **Completed**: 2026-03-02

### Per-Chromosome Counts

| Chr | Variants | Genotypes |
|-----|----------|-----------|
| 1 | 6,468,094 | 856,833,077 |
| 2 | 7,081,600 | 905,151,340 |
| 3 | 5,832,276 | 770,277,845 |
| 4 | 5,732,585 | 815,320,789 |
| 5 | 5,315,763 | 675,859,012 |
| 6 | 5,064,119 | 723,296,205 |
| 7 | 4,816,715 | 651,999,373 |
| 8 | 5,749,210 | 741,046,750 |
| 9 | 4,160,687 | 544,866,705 |
| 10 | 6,829,438 | 935,696,687 |
| 11 | 4,045,628 | 554,921,244 |
| 12 | 3,868,428 | 525,086,064 |
| 13 | 2,857,916 | 415,013,722 |
| 14 | 2,655,067 | 358,406,904 |
| 15 | 2,424,689 | 322,642,518 |
| 16 | 2,697,949 | 336,727,261 |
| 17 | 2,329,288 | 298,962,800 |
| 18 | 2,267,185 | 313,656,136 |
| 19 | 1,832,506 | 251,316,210 |
| 20 | 1,812,841 | 232,315,139 |
| 21 | 1,105,538 | 164,513,093 |
| 22 | 1,103,547 | 149,485,602 |
| X | 3,468,093 | 4,349,552,260 |
| Y | 62,042 | 76,497,786 |
| **Total** | **89,581,204** | **15,969,444,522** |

### Verification
- [x] Variant count matches expected for chr22 (1,103,547)
- [x] AF spot-check: VCF vs computed AF match (diff < 0.001)
- [x] Population AF (JPT): computed successfully
- [x] Phenotype-based AF (diabetes vs control): query works
- [x] All 24 chromosomes loaded (89.6M variants, ~16B genotypes)
- [x] Final cross-chromosome verification: all 24 have data, population AF spot-check passed
- [x] Athena query integration verified via `s3tablescatalog`

### Athena Integration
- **Athena Data Catalog**: `s3tablescatalog` → Glue catalog-id `664263524008:s3tablescatalog/tommo-poc-iceberg`
- **Database**: `genomics` (4 tables: variants, genotypes, samples, phenotypes)
- **Lake Formation role**: `S3TablesRoleForLakeFormation` (path: `/service-role/`)
  - Registered with `--with-privileged-access --with-federation`
  - AWS managed policy: `AmazonS3TablesLakeFormationServiceRole`
- **Key fix**: role ARN must include `/service-role/` path; Glue catalog-id uses `s3tablescatalog/tommo-poc-iceberg` (bucket-specific child catalog)

#### Sample Athena Queries Tested
```sql
-- Total variants
SELECT COUNT(*) FROM variants;  -- 89,581,204 (3s)

-- Per-chromosome genotype counts
SELECT chrom, COUNT(*) FROM genotypes GROUP BY chrom;  -- 15.97B total (4s)

-- Population AF for specific variant
SELECT s.super_pop, SUM(g.allele_count) AS ac
FROM genotypes g JOIN samples s ON g.sample_id = s.sample_id
WHERE g.chrom = '22' AND g.pos = 16058766
GROUP BY s.super_pop;  -- AFR=182, AMR=228, EAS=414, EUR=257, SAS=262 (3s)

-- Diabetes vs Control AF
SELECT CASE WHEN p.diabetes THEN 'Diabetes' ELSE 'Control' END,
       CAST(SUM(g.allele_count) AS DOUBLE)/(COUNT(DISTINCT g.sample_id)*2) AS af
FROM genotypes g JOIN phenotypes p ON g.sample_id = p.sample_id
WHERE g.chrom = '22' AND g.pos = 16058766
GROUP BY p.diabetes;  -- Control=0.56, Diabetes=0.58 (3s)
```

---

## Performance & Cost Analysis

**Date**: 2026-03-02
**Athena Workgroup**: `tommo-poc` (10 GB scan limit, CloudWatch metrics enabled)

### Partition Pruning
- `chrom` partition pruning confirmed via EXPLAIN — single chromosome queries scan 1/24 of data
- Iceberg metadata queries (COUNT) scan 0 MB (metadata-only)

### File Layout (S3 Tables Auto-Compaction)

| Table | Files | Total Size | Avg File | Min | Max |
|-------|-------|-----------|----------|-----|-----|
| variants | 57 | ~1 GB | 17 MB | 24 KB | 76 MB |
| genotypes | 86 | ~26 GB | 318 MB | 138 KB | 719 MB |

- 10,000+ batch appends compacted to 57–86 files by S3 Tables auto-maintenance
- ~10K snapshots per table (auto-expiration managed by S3 Tables)

### Query Cost Benchmark

| Query Pattern | chr22 Scan | chr22 Time | chr1 Scan | chr1 Time | Cost |
|---------------|-----------|-----------|----------|----------|------|
| COUNT (*) metadata | 0 MB | 2.7s | 0 MB | 3.4s | $0.00005 |
| Single variant lookup | 0.3 MB | 2.3s | 0 MB | 3.2s | $0.00005 |
| 1 variant genotypes | 0.6 MB | 3.0s | 0.4 MB | 3.5s | $0.00005 |
| Population AF (1 var) | 0.6 MB | 3.3s | 0.4 MB | 5.6s | $0.00005 |
| Diabetes AF (1 var) | 0.6 MB | 3.5s | 0.4 MB | 5.8s | $0.00005 |
| AF range scan | 2.4 MB | 2.2s | 6.1 MB | 2.3s | $0.00005 |
| Rare variants (AF<0.01) | — | — | 6.1 MB | 2.3s | $0.00005 |
| Top common variants | — | — | 20.4 MB | 2.8s | $0.0001 |
| Genome-wide AF>0.05 | 83 MB | 2.5s | — | — | $0.0004 |
| EAS AF JOIN | 236 MB | 13.5s | 1,380 MB | 15.5s | $0.001–0.007 |
| Multi-chr genotype join | 458 MB | 13.4s | — | — | $0.002 |

### Monthly Cost Estimate

| Item | Cost/Month |
|------|-----------|
| S3 Tables storage (~27 GB) | ~$0.69 |
| Athena queries (1K point + 100 analytic/day) | ~$7.50 |
| S3 result storage | ~$0.01 |
| **Total** | **~$8.20** |

### Key Findings
- Point queries (single variant AF, phenotype comparison): **3–6 seconds, $0.00005** regardless of chromosome size
- chr1 (6x larger than chr22) shows identical point query performance — partition pruning effective
- Large JOIN queries scale linearly with partition size (chr1 1.4GB vs chr22 236MB)
- S3 Tables auto-compaction keeps file count optimal without manual OPTIMIZE

---

## Layer 3: REST API — Authentication & Caching

**Date**: 2026-03-03
**API**: `tommo-poc-api` (`1o1k4f1gv2`), stage `v1`
**Base URL**: `https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1`

### API Key Authentication
- [x] `/health` resource — explicit GET, `apiKeyRequired: false` (unauthenticated)
- [x] `{proxy+}` ANY — `apiKeyRequired: true`
- [x] `/` ANY — `apiKeyRequired: true`
- [x] API key: `tommo-poc-key` (saved to `/tmp/tommo-api-key.txt`)
- [x] Usage plan: `tommo-poc-plan` — 50 req/s, burst 100, quota 10K/day

### API Gateway Cache
- [x] Cache cluster: 0.5 GB ($14/mo)
- [x] TTL: 3600s (1 hour) — safe for static 1000 Genomes data
- [x] Encryption: enabled
- [x] Cache key: resource path (covers point variant lookups)

### Endpoint Summary

| Endpoint | Auth | Description |
|----------|------|-------------|
| `GET /health` | None | Health check |
| `GET /variants/{chrom}/{pos}` | API key | Single variant lookup |
| `GET /variants/{chrom}?af_min&af_max&limit` | API key | AF range query |
| `GET /af/population/{chrom}/{pos}` | API key | Population-level AF |
| `GET /af/phenotype/{chrom}/{pos}?...` | API key | Custom phenotype-stratified AF |

### Custom Phenotype Criteria (2026-03-07)
- `/af/phenotype` endpoint extended with query parameters for flexible case/control grouping
- Supported params: `diabetes`, `hba1c_min/max`, `bmi_min/max`, `age_min/max`
- Multiple params combined with AND; defaults to `diabetes=true` (backward compatible)
- Input validation: whitelisted columns, type-checked values, prevents SQL injection
- Lambda code saved in `api/` directory (lambda_function.py, athena_client.py, queries.py)

### CloudFront CDN Cache (2026-03-07)
- [x] Distribution: `E2GV5PC7I0FBYZ` → `d2j6d8czbgjyup.cloudfront.net`
- [x] Cache key: **path + all query strings** (separate cache per phenotype params)
- [x] Origin request: forwards `x-api-key` header (not included in cache key)
- [x] TTL: 3600s default, 86400s max
- [x] Compression: gzip + brotli
- [x] API Gateway cache disabled → replaced by CloudFront (saves $14/mo)
- **Performance**: cold 3-5s (Athena) → warm **17-28ms** (~150x speedup)

### Scripts
- `scripts/21_deploy_lambda.sh` — package + deploy Lambda function
- `scripts/22_create_api_gateway.sh` — API key + usage plan setup
- `scripts/23_test_api.sh` — auth + endpoint + phenotype criteria + security tests
- `scripts/24_create_cloudfront.sh` — CloudFront distribution + cache/origin policies

### Updated Monthly Cost Estimate

| Item | Cost/Month |
|------|-----------|
| S3 Tables storage (~27 GB) | ~$0.69 |
| Athena queries (reduced by CF cache) | ~$3.00 |
| S3 result storage | ~$0.01 |
| API Gateway requests | ~$3.50 |
| Lambda invocations (reduced by CF cache) | ~$0.20 |
| CloudFront (10M req/mo, 1GB transfer) | ~$1.00 |
| **Total** | **~$8.40** |
