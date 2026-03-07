# API Reference

**CloudFront URL** (recommended): `https://d2j6d8czbgjyup.cloudfront.net`
**API Gateway URL** (direct): `https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1`

## Authentication

All endpoints except `/health` require an API key via the `x-api-key` header.

```bash
curl -H "x-api-key: YOUR_API_KEY" https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1/variants/22/16058766
```

Requests without a valid API key return `403 Forbidden`:
```json
{"message": "Forbidden"}
```

### Rate Limits

| Limit | Value |
|-------|-------|
| Rate | 50 requests/second |
| Burst | 100 requests |
| Daily quota | 10,000 requests |

Exceeding limits returns `429 Too Many Requests`.

---

## Endpoints

### GET /health

Health check endpoint. No authentication required.

**Response** `200 OK`:
```json
{"status": "ok"}
```

---

### GET /variants/{chrom}/{pos}

Look up a single variant by chromosome and position.

**Path Parameters**:
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| chrom | string | Chromosome (1-22, X, Y) | `22` |
| pos | integer | Genomic position | `16058766` |

**Response** `200 OK`:
```json
{
  "status": "success",
  "query_time_ms": 3137,
  "count": 1,
  "data": [
    {
      "chrom": "22",
      "pos": "16058766",
      "variant_id": "rs3001810",
      "ref": "G",
      "alt": "A",
      "variant_type": "SNP",
      "global_af": "0.268171",
      "an": "5008",
      "non_ref_count": "1189"
    }
  ]
}
```

---

### GET /variants/{chrom}

Query variants by allele frequency range within a chromosome.

**Path Parameters**:
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| chrom | string | Chromosome (1-22, X, Y) | `22` |

**Query Parameters**:
| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| af_min | float | 0 | Minimum allele frequency |
| af_max | float | 1 | Maximum allele frequency |
| limit | integer | 100 | Maximum results to return |

**Example**:
```bash
curl -H "x-api-key: $KEY" \
  "https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1/variants/22?af_min=0.1&af_max=0.5&limit=5"
```

**Response** `200 OK`:
```json
{
  "status": "success",
  "query_time_ms": 2450,
  "count": 5,
  "data": [
    {
      "chrom": "22",
      "pos": "16050075",
      "variant_id": "rs587697622",
      "ref": "A",
      "alt": "G",
      "variant_type": "SNP",
      "global_af": "0.139",
      "an": "5008"
    }
  ]
}
```

---

### GET /af/population/{chrom}/{pos}

Get allele frequency broken down by super-population (AFR, AMR, EAS, EUR, SAS).

**Path Parameters**:
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| chrom | string | Chromosome (1-22, X, Y) | `22` |
| pos | integer | Genomic position | `16058766` |

**Example**:
```bash
curl -H "x-api-key: $KEY" \
  "https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1/af/population/22/16058766"
```

**Response** `200 OK`:
```json
{
  "status": "success",
  "query_time_ms": 3640,
  "chrom": "22",
  "pos": 16058766,
  "populations": [
    {"super_pop": "AFR", "n_samples": "172", "ac": "182", "af": "0.529"},
    {"super_pop": "AMR", "n_samples": "195", "ac": "228", "af": "0.584"},
    {"super_pop": "EAS", "n_samples": "334", "ac": "414", "af": "0.619"},
    {"super_pop": "EUR", "n_samples": "222", "ac": "257", "af": "0.578"},
    {"super_pop": "SAS", "n_samples": "226", "ac": "262", "af": "0.579"}
  ]
}
```

**Population codes**:
| Code | Population | Samples |
|------|-----------|---------|
| AFR | African | 661 |
| AMR | Ad Mixed American | 347 |
| EAS | East Asian | 504 |
| EUR | European | 503 |
| SAS | South Asian | 489 |

---

### GET /af/phenotype/{chrom}/{pos}

Get allele frequency stratified by custom phenotype criteria (case vs control).
Supports flexible case group definition via query parameters.

**Path Parameters**:
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| chrom | string | Chromosome (1-22, X, Y) | `22` |
| pos | integer | Genomic position | `16058766` |

**Query Parameters** (all optional, combined with AND):
| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| diabetes | string | `true` or `false` | `diabetes=true` |
| hba1c_min | float | HbA1c >= threshold | `hba1c_min=8.6` |
| hba1c_max | float | HbA1c <= threshold | `hba1c_max=5.5` |
| bmi_min | float | BMI >= threshold | `bmi_min=30` |
| bmi_max | float | BMI <= threshold | `bmi_max=25` |
| age_min | float | Age >= threshold | `age_min=60` |
| age_max | float | Age <= threshold | `age_max=40` |

No parameters defaults to `diabetes=true` (backward compatible).

**Examples**:
```bash
# Default: diabetes vs control
curl -H "x-api-key: $KEY" \
  "https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1/af/phenotype/22/16058766"

# Custom: HbA1c >= 8.6
curl -H "x-api-key: $KEY" \
  "https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1/af/phenotype/22/16058766?hba1c_min=8.6"

# Compound: diabetes AND BMI >= 30
curl -H "x-api-key: $KEY" \
  "https://1o1k4f1gv2.execute-api.ap-northeast-1.amazonaws.com/v1/af/phenotype/22/16058766?diabetes=true&bmi_min=30"
```

**Response** `200 OK`:
```json
{
  "status": "success",
  "query_time_ms": 3800,
  "chrom": "22",
  "pos": 16058766,
  "criteria": "diabetes=true AND bmi>=30.0",
  "groups": [
    {"cohort": "Case(diabetes=true, bmi>=30.0)", "n_samples": "9", "ac": "12", "af": "0.667"},
    {"cohort": "Control", "n_samples": "1180", "ac": "1331", "af": "0.564"}
  ]
}
```

---

## Input Validation & Security

All inputs are validated before query execution to prevent SQL injection:

- **Chromosome**: must be one of `1`-`22`, `X`, `Y`
- **Position**: must be integer between 1 and 300,000,000
- **AF values**: must be float between 0.0 and 1.0
- **Limit**: must be integer between 1 and 10,000
- **Phenotype params**: column names are whitelisted (`hba1c`, `bmi`, `age`, `diabetes`); numeric values are parsed and validated; boolean values must be `true` or `false`

Invalid inputs return `400 Bad Request`:
```json
{"error": "Invalid chromosome: 99"}
{"error": "diabetes must be 'true' or 'false'"}
```

## Error Responses

| HTTP Code | Meaning | Cause |
|-----------|---------|-------|
| 400 | Bad Request | Invalid input parameters |
| 403 | Forbidden | Missing or invalid API key |
| 404 | Not Found | Unknown endpoint path |
| 429 | Too Many Requests | Rate/quota limit exceeded |
| 500 | Internal Server Error | Lambda or Athena failure |

## Performance

| Query Type | Uncached (Athena) | Cached (CloudFront) |
|------------|-------------------|---------------------|
| Single variant | 2-3s | ~20ms |
| AF range (limit 100) | 2-3s | ~20ms |
| Population AF | 3-5s | ~20ms |
| Phenotype AF (any criteria) | 3-5s | ~20ms |

- **CloudFront cache**: path + all query strings as cache key
- Cache TTL: 3600s default (1 hour), 86400s max (24 hours)
- Different query parameters = different cache entries
- First request after TTL expiry triggers a fresh Athena query
- `x-cache: Hit from cloudfront` header indicates cache hit
