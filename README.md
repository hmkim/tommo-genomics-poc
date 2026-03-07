# ToMMO Genomics PoC

Proof-of-concept genomics data platform on AWS, built with 1000 Genomes Phase 3 data. Demonstrates a serverless lakehouse architecture: raw VCFs on S3, Apache Iceberg tables via S3 Tables, Athena for SQL analytics, and a REST API fronted by API Gateway with caching.

## Architecture

```
1000 Genomes FTP
      |
      v
  S3 (raw VCF)         Layer 1: 24 chromosomes, 17.4 GB
      |
      v
  S3 Tables (Iceberg)   Layer 2: 89.6M variants, ~16B genotypes
      |
      v
  Athena (SQL)           Query engine over Iceberg via s3tablescatalog
      |
      v
  Lambda + API Gateway   Layer 3: REST API with API key auth + 0.5 GB cache
```

**Region**: `ap-northeast-1` (Tokyo)

## Data Summary

| Table | Rows | Partitioned By |
|-------|------|----------------|
| variants | 89,581,204 | chrom |
| genotypes | 15,969,444,522 | chrom |
| samples | 2,504 | — |
| phenotypes | 2,504 | — |

- **Format**: Sparse tall — genotypes table stores only non-reference (0|0 excluded)
- **Source**: [1000 Genomes Phase 3](https://www.internationalgenome.org/data-portal/data-collection/phase-3) (2,504 samples, 24 chromosomes)
- **Phenotypes**: Simulated (HbA1c, diabetes, BMI, age)

## API

**Base URL**: `https://<API_ID>.execute-api.ap-northeast-1.amazonaws.com/v1`

All endpoints except `/health` require an `x-api-key` header.

| Endpoint | Auth | Description |
|----------|------|-------------|
| `GET /health` | None | Health check |
| `GET /variants/{chrom}/{pos}` | API key | Single variant lookup |
| `GET /variants/{chrom}?af_min=&af_max=&limit=` | API key | Allele frequency range query |
| `GET /af/population/{chrom}/{pos}` | API key | Population-level allele frequency |
| `GET /af/phenotype/{chrom}/{pos}` | API key | Phenotype-stratified allele frequency |

### Example

```bash
# Health check (no key required)
curl https://<API_ID>.execute-api.ap-northeast-1.amazonaws.com/v1/health

# Variant lookup (API key required)
curl -H "x-api-key: $TOMMO_API_KEY" \
  https://<API_ID>.execute-api.ap-northeast-1.amazonaws.com/v1/variants/22/16058766

# Population allele frequency
curl -H "x-api-key: $TOMMO_API_KEY" \
  https://<API_ID>.execute-api.ap-northeast-1.amazonaws.com/v1/af/population/22/16058766
```

See [docs/api.md](docs/api.md) for full API reference and [docs/examples.md](docs/examples.md) for rich query examples including population comparisons, disease associations, and multi-criteria phenotype analysis.

## Project Structure

```
scripts/
  01_create_s3_bucket.sh        # Layer 1: S3 bucket
  02_upload_vcf_to_s3.sh        # Layer 1: FTP → S3 transfer
  03_verify_uploads.sh          # Layer 1: verify uploads
  10_setup_environment.sh       # Layer 2: Python 3.11 + PyIceberg
  11_create_table_bucket.sh     # Layer 2: S3 Table Bucket + namespace
  12_create_iceberg_tables.py   # Layer 2: create 4 Iceberg tables
  13_load_samples.py            # Layer 2: load samples + phenotypes
  14_load_vcf.py                # Layer 2: core VCF → Iceberg ETL
  15_verify_layer2.py           # Layer 2: chr22 verification
  16_load_all_chromosomes.sh    # Layer 2: batch loader (all 24 chr)
  17_final_verification.py      # Layer 2: final report
  22_create_api_gateway.sh      # Layer 3: API key auth + cache setup
  23_test_api.sh                # Layer 3: auth + endpoint + cache tests
  common.py                     # Shared PyIceberg catalog config + VCF helpers
docs/
  progress.md                   # Detailed per-chromosome status and metrics
  architecture.md               # Architecture and AWS resource details
  api.md                        # API reference
```

## AWS Resources

| Resource | Name / ID | Purpose |
|----------|-----------|---------|
| S3 Bucket | `tommo-poc-nrt` | Raw VCF + metadata storage |
| S3 Table Bucket | `tommo-poc-iceberg` | Iceberg table storage |
| Lambda | `tommo-poc-genomics-api` | API handler (Python 3.11) |
| API Gateway | `tommo-poc-api` (`<API_ID>`) | REST API + cache |
| Athena Workgroup | `tommo-poc` | Query execution (10 GB scan limit) |
| IAM Role | `tommo-poc-lambda-role` | Lambda execution role |

## Performance

| Query Type | Latency (uncached) | Latency (cached) | Cost |
|------------|-------------------|-------------------|------|
| Single variant | 2-3s | ~125ms | $0.00005 |
| Population AF | 3-6s | ~125ms | $0.00005 |
| AF range scan | 2-3s | ~125ms | $0.00005 |

Cache: 0.5 GB, TTL 3600s (1 hour). Static data (1000 Genomes Phase 3) — long TTL is safe.

## Monthly Cost Estimate

| Item | Cost |
|------|------|
| S3 Tables storage (~27 GB) | ~$0.69 |
| Athena queries (1K point + 100 analytic/day) | ~$7.50 |
| API Gateway cache (0.5 GB) | ~$14.00 |
| API Gateway requests (~35K/day) | ~$3.50 |
| Lambda invocations (~35K/day) | ~$0.50 |
| **Total** | **~$26/mo** |

## Setup

Scripts are numbered in execution order. Each layer builds on the previous:

```bash
# Layer 1: Raw VCF data on S3
bash scripts/01_create_s3_bucket.sh
bash scripts/02_upload_vcf_to_s3.sh
bash scripts/03_verify_uploads.sh

# Layer 2: Iceberg tables
bash scripts/10_setup_environment.sh
bash scripts/11_create_table_bucket.sh
python3.11 scripts/12_create_iceberg_tables.py
python3.11 scripts/13_load_samples.py
bash scripts/16_load_all_chromosomes.sh   # runs 14_load_vcf.py for each chr
python3.11 scripts/17_final_verification.py

# Layer 3: REST API with auth + cache
bash scripts/22_create_api_gateway.sh
bash scripts/23_test_api.sh
```

## Key Technical Decisions

- **Sparse tall format**: Genotypes table only stores non-reference calls (0|0 excluded), reducing ~16B rows from ~225B possible
- **S3 Tables**: Managed Iceberg with auto-compaction and snapshot expiration — no manual OPTIMIZE needed
- **Partition by chromosome**: Enables partition pruning — point queries scan <1 MB regardless of chromosome size
- **API Gateway cache**: 28x speedup for repeated queries; avoids Athena cost for hot paths
- **API key auth**: Simple, sufficient for PoC; production would use Cognito or IAM auth
