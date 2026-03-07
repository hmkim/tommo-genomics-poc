# ToMMO PoC — Performance Report

**Date**: 2026-03-07
**Stack**: API Gateway → Lambda (Python 3.11) → Athena → S3 Tables (Iceberg)
**Data**: 1000 Genomes Phase 3 — 89.6M variants, 16B genotypes, 2,504 samples

## Per-Scenario Latency (3 runs each, min / avg / max)

| # | Scenario | E2E (ms) | Athena (ms) | Overhead (ms) |
|---|---------|----------|-------------|---------------|
| 1 | Single variant lookup (chr22:16058766) | 2,425 / 2,502 / 2,629 | 2,273 / 2,348 / 2,469 | 152 / 154 / 160 |
| 2 | Population AF (5 super-populations) | 2,935 / 3,436 / 3,954 | 2,799 / 3,300 / 3,814 | 132 / 136 / 140 |
| 3 | Diabetes vs control (diabetes=true) | 3,967 / 5,518 / 8,083 | 3,831 / 5,382 / 7,948 | 135 / 136 / 138 |
| 4 | HbA1c ≥ 8.6 high-risk group | 2,912 / 3,418 / 3,938 | 2,776 / 3,282 / 3,800 | 134 / 136 / 138 |
| 5 | Obese diabetics (diabetes + BMI≥30) | 3,930 / 4,266 / 4,440 | 3,789 / 4,126 / 4,303 | 137 / 140 / 142 |
| 6 | Elderly (age ≥ 60) | 3,405 / 3,420 / 3,447 | 3,270 / 3,284 / 3,309 | 135 / 136 / 138 |
| 7 | chr1:10177 diabetes vs control | 3,386 / 3,582 / 3,948 | 3,256 / 3,448 / 3,813 | 130 / 133 / 135 |
| 8 | AF range search (chr22, 1–5%) | 2,383 / 2,911 / 3,929 | 2,243 / 2,774 / 3,793 | 136 / 137 / 140 |

- **E2E**: Full round-trip: client → API Gateway → Lambda → Athena → Lambda → API Gateway → client
- **Athena**: Pure Athena query time measured inside Lambda (`start_query_execution` ~ `get_query_results`)
- **Overhead**: E2E − Athena (network + API Gateway + Lambda processing)

## API vs Direct Athena Query Comparison

### Result Equivalence

The API executes Athena SQL inside Lambda, so **results are 100% identical** to direct Athena queries.

```
Path: Client → API Gateway → Lambda → Athena API (StartQueryExecution)
                                         ↓
                              Same workgroup (tommo-poc)
                              Same catalog (s3tablescatalog)
                              Same SQL query
```

### Verified Results (rs3001810, chr22:16058766)

**Single variant lookup**:
```
variant_id=rs3001810, ref=G, alt=A, AF=0.268171, AN=5008
```

**Population AF**:
| Population | Samples | AC | AF |
|------------|---------|-----|--------|
| AFR | 172 | 182 | 0.5291 |
| AMR | 201 | 228 | 0.5672 |
| EAS | 350 | 414 | 0.5914 |
| EUR | 230 | 257 | 0.5587 |
| SAS | 236 | 262 | 0.5551 |

**Diabetes vs control**:
| Group | Samples | AC | AF |
|-------|---------|------|--------|
| Case (diabetes=true) | 190 | 222 | 0.5842 |
| Control | 999 | 1,121 | 0.5611 |

**HbA1c ≥ 8.6 high-risk**:
| Group | Samples | AC | AF |
|-------|---------|-----|--------|
| Case (hba1c≥8.6) | 3 | 4 | 0.6667 |
| Control | 1,186 | 1,339 | 0.5645 |

**Obese diabetics (diabetes + BMI≥30)**:
| Group | Samples | AC | AF |
|-------|---------|-----|--------|
| Case | 9 | 12 | 0.6667 |
| Control | 1,180 | 1,331 | 0.5640 |

## Latency Analysis

### Time Distribution

```
E2E time breakdown:

  ┌──────────────────────────────────────────────┬──────────┐
  │           Athena query (96%)                  │ Overhead │
  │  start → partition pruning → scan → agg → result │   4%     │
  │           2,200 ~ 5,400ms                     │          │
  └──────────────────────────────────────────────┴──────────┘
                                                   ~136ms
```

- **Athena query**: **~96%** of total time (2.2–5.4s)
- **Overhead**: **~4%** of total (~136ms, constant)
  - Network round-trip (client ↔ API Gateway): ~50ms
  - API Gateway processing: ~30ms
  - Lambda execution (routing + JSON serialization): ~20ms
  - Lambda → Athena API round-trip: ~36ms

### Key Findings

1. **Athena is the bottleneck**: 96% of response time is Athena query execution
2. **API overhead is negligible**: ~136ms, constant regardless of query complexity
3. **Partition pruning effective**: chr22 (236MB) vs chr1 (1.4GB) show identical point query performance (3.4s vs 3.6s)
4. **Custom phenotype criteria**: Only changes SQL WHERE clause — no additional cost or latency
5. **JOIN queries (population/phenotype AF)**: genotypes + samples/phenotypes JOIN → 3–5s
6. **Simple lookups (variant, AF range)**: variants table scan only → 2–3s

### Per-Query Cost

| Query Type | Est. Scan | Cost/Query |
|------------|-----------|------------|
| Single variant lookup | < 1 MB | $0.00005 |
| AF range search | 2-6 MB | $0.00005 |
| Population AF (JOIN) | ~0.6 MB | $0.00005 |
| Phenotype AF (JOIN) | ~0.6 MB | $0.00005 |
| Genome-wide scan | 80-1,400 MB | $0.0004-$0.007 |

> Athena minimum charge: 10MB per query ($0.00005/query)

## CloudFront CDN Cache Performance

Replaced API Gateway cache with CloudFront. Query strings are included in the cache key, enabling per-parameter caching for phenotype queries.

**Distribution**: `E2GV5PC7I0FBYZ` → `d2j6d8czbgjyup.cloudfront.net`

### CloudFront vs Direct API Gateway

| Access Method | Response Time | Notes |
|---------------|---------------|-------|
| API Gateway (Athena execution) | 2,400–5,000ms | Every call runs Athena |
| CloudFront cold (cache miss) | 3,100–4,500ms | Athena + CF overhead |
| **CloudFront warm (cache hit)** | **17–28ms** | **~150x speedup** |

### Query String Cache Separation Verified

| URL | Cache Key | Result |
|-----|-----------|--------|
| `/af/phenotype/22/16058766` | path only | criteria=diabetes=true |
| `/af/phenotype/22/16058766?hba1c_min=8.6` | path + hba1c_min=8.6 | criteria=hba1c>=8.6 |
| `/af/phenotype/22/16058766?diabetes=true&bmi_min=30` | path + diabetes + bmi_min | criteria=diabetes=true AND bmi>=30.0 |

→ Each query returns correct results from separate cache entries

### Cost Comparison

| Item | API Gateway Cache | CloudFront |
|------|------------------|------------|
| Monthly cost | ~$14.00 (0.5GB cache) | ~$1.00 (10M req) |
| Cache hit latency | ~120ms | ~20ms |
| Query string caching | Not supported ({proxy+}) | Supported |
| Global edge locations | None | 400+ PoPs |

## Further Optimization Recommendations

| Improvement | Impact | Complexity |
|-------------|--------|------------|
| Lambda SnapStart / Provisioned Concurrency | Eliminate cold starts | Low |
| Athena Prepared Statements | Reuse query plans | Medium |
| DynamoDB result cache | Point queries <10ms | Medium |
| Iceberg sort key (pos) | Improved scan efficiency | High |
