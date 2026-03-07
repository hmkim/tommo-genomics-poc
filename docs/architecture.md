# Architecture

## Overview

Three-layer serverless lakehouse architecture on AWS (ap-northeast-1):

```
                     +-----------------------+
                     |   1000 Genomes FTP    |
                     |  (ftp-trace.ncbi...)  |
                     +-----------+-----------+
                                 |
                          FTP streaming
                                 |
                                 v
                  +-----------------------------+
    Layer 1       |      S3: tommo-poc-nrt      |
    (Raw)         |   raw/vcf/   (24 VCF+TBI)  |
                  |   raw/metadata/ (6 files)   |
                  |         17.4 GB             |
                  +-------------+---------------+
                                |
                     PyIceberg ETL (14_load_vcf.py)
                     stream + parse + batch append
                                |
                                v
                  +-----------------------------+
    Layer 2       |  S3 Tables: tommo-poc-iceberg|
    (Iceberg)     |  namespace: genomics        |
                  |  +---------+-----------+    |
                  |  | variants| genotypes |    |
                  |  | 89.6M   | ~16B      |    |
                  |  +---------+-----------+    |
                  |  | samples |phenotypes |    |
                  |  | 2,504   | 2,504     |    |
                  |  +---------+-----------+    |
                  |  Partitioned by chrom (~27GB)|
                  +-------------+---------------+
                                |
                       Athena (s3tablescatalog)
                       SQL over Iceberg tables
                                |
                                v
                  +-----------------------------+
    Layer 3       |    Lambda: genomics-api     |
    (API)         |    Python 3.11, 256MB       |
                  +-------------+---------------+
                                |
                  +-----------------------------+
                  |  API Gateway: tommo-poc-api  |
                  |  Stage: v1                  |
                  |  API key auth on all but    |
                  |    /health                  |
                  |  0.5 GB cache, TTL 3600s    |
                  +-----------------------------+
                                |
                                v
                           Clients
                   (x-api-key header required)
```

## Layer 1: Raw VCF Storage

**S3 Bucket**: `s3://tommo-poc-nrt`

| Prefix | Contents | Count | Size |
|--------|----------|-------|------|
| `raw/vcf/` | Gzipped VCF + tabix index files | 48 (24 VCF + 24 TBI) | 17.4 GB |
| `raw/metadata/` | Panel, PED, READMEs | 6 | <1 MB |

**Source**: 1000 Genomes Phase 3 (`ftp-trace.ncbi.nih.gov/1000genomes/ftp/release/20130502/`)

VCF naming convention:
- Autosomes: `ALL.chr{N}.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz`
- chrX: uses `v1b` instead of `v5a`
- chrY: `ALL.chrY.phase3_integrated_v1b.20130502.genotypes.vcf.gz`

## Layer 2: Iceberg Tables

**S3 Table Bucket**: `tommo-poc-iceberg`
**Table Bucket ARN**: `arn:aws:s3tables:ap-northeast-1:664263524008:bucket/tommo-poc-iceberg`

### Table Schemas

**variants** (partitioned by `chrom`)

| Column | Type | Description |
|--------|------|-------------|
| chrom | string | Chromosome (1-22, X, Y) |
| pos | long | Genomic position |
| variant_id | string | rsID (nullable) |
| ref | string | Reference allele |
| alt | string | Alternate allele(s) |
| variant_type | string | SNP, INDEL, etc. |
| ns | int | Number of samples with data |
| an | int | Total alleles genotyped |
| global_af | double | Global allele frequency |
| dp | int | Total read depth |
| is_multi_allelic | boolean | Has multiple alt alleles |
| non_ref_count | int | Samples with non-ref genotype |

**genotypes** (partitioned by `chrom`) — sparse: 0|0 excluded

| Column | Type | Description |
|--------|------|-------------|
| chrom | string | Chromosome |
| pos | long | Genomic position |
| sample_id | string | Sample identifier |
| gt | string | Genotype (e.g. "0|1", "1|1") |
| allele_count | int | Number of alt alleles (0, 1, or 2) |

**samples**

| Column | Type | Description |
|--------|------|-------------|
| sample_id | string | Sample identifier |
| pop | string | Population (e.g. JPT, CEU) |
| super_pop | string | Super-population (AFR, AMR, EAS, EUR, SAS) |
| gender | string | male/female |

**phenotypes** (simulated)

| Column | Type | Description |
|--------|------|-------------|
| sample_id | string | Sample identifier |
| hba1c | double | HbA1c value |
| diabetes | boolean | Diabetes flag (~15.5% prevalence) |
| bmi | double | Body mass index |
| age | int | Age in years |

### Storage Details

- **Total size**: ~27 GB (1 GB variants + 26 GB genotypes)
- **File count**: 57 variant files, 86 genotype files (auto-compacted by S3 Tables)
- **Snapshots**: ~10K per table (managed by S3 Tables auto-expiration)

### Athena Integration

- **Data catalog**: `s3tablescatalog`
- **Glue catalog ID**: `664263524008:s3tablescatalog/tommo-poc-iceberg`
- **Database**: `genomics`
- **Workgroup**: `tommo-poc` (10 GB scan limit)
- **Lake Formation role**: `S3TablesRoleForLakeFormation` (registered with `--with-privileged-access --with-federation`)

## Layer 3: REST API

### Lambda

- **Function**: `tommo-poc-genomics-api`
- **Runtime**: Python 3.11
- **Memory**: 256 MB
- **Timeout**: 30 seconds
- **Role**: `tommo-poc-lambda-role` (IAM policy + Lake Formation grants)

The Lambda handler uses Athena to query the Iceberg tables via `s3tablescatalog`. Query results are polled and returned as JSON.

### API Gateway

- **API**: `tommo-poc-api` (ID: `1o1k4f1gv2`)
- **Type**: Regional REST API
- **Stage**: `v1`

**Resources**:

| Resource | Method | API Key Required | Purpose |
|----------|--------|-----------------|---------|
| `/` | ANY | Yes | Root (catch-all) |
| `/health` | GET | No | Health check |
| `/{proxy+}` | ANY | Yes | All other endpoints |

**Authentication**:
- API key: `tommo-poc-key` (header: `x-api-key`)
- Usage plan: `tommo-poc-plan`
  - Rate limit: 50 requests/second
  - Burst: 100 requests
  - Daily quota: 10,000 requests

**Caching**:
- Cache size: 0.5 GB
- TTL: 3600 seconds (1 hour)
- Encryption: enabled
- Cache key: resource path

## Data Flow: API Request

```
Client → API Gateway
           |
           ├── /health (no auth) → Lambda → {"status": "ok"}
           |
           └── /variants/22/16058766 (API key check)
                  |
                  ├── Cache HIT → return cached response (~125ms)
                  |
                  └── Cache MISS → Lambda
                         |
                         └── Athena query (s3tablescatalog.genomics)
                                |
                                └── Iceberg scan (partition: chrom=22)
                                       |
                                       └── Response → cache + return (~3-5s)
```

## Key Gotchas

1. **Athena catalog name**: Use `s3tablescatalog` (NOT `s3tablescatalog/tommo-poc-iceberg`) in `QueryExecutionContext`
2. **Glue catalog ID**: Uses bucket-specific child catalog `s3tablescatalog/tommo-poc-iceberg`
3. **Lake Formation role ARN**: Must include `/service-role/` path
4. **Column names**: Must be lowercase for Athena/Glue compatibility
5. **S3 Tables commit conflicts**: Background maintenance causes optimistic concurrency errors; use retry with exponential backoff
6. **EC2 credentials**: Use `unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN` to use instance role instead of expired SSO tokens
