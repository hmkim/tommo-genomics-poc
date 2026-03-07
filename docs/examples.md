# Query Examples

Practical examples for genomics researchers using the ToMMO PoC API.
All examples use `curl` with the CloudFront endpoint.

```bash
# Setup
export API_KEY="your-api-key"
export BASE="https://<CF_DOMAIN>.cloudfront.net"
```

---

## 1. Basic Variant Lookup

**Goal**: Look up a known variant by chromosome and position.

```bash
curl -s -H "x-api-key: $API_KEY" "$BASE/variants/22/16058766" | jq .
```

**Result**:
```json
{
  "variant_id": "rs3001810",
  "chrom": "22", "pos": "16058766",
  "ref": "G", "alt": "A",
  "variant_type": "SNP",
  "global_af": "0.268171",
  "an": "5008",
  "non_ref_count": "1189"
}
```

**Interpretation**: rs3001810 is a G>A SNP with a global allele frequency of ~26.8% across 2,504 samples (5,008 alleles).

---

## 2. Population Frequency Comparison

**Goal**: Compare allele frequencies across the 5 super-populations to identify population-specific frequency differences.

```bash
curl -s -H "x-api-key: $API_KEY" "$BASE/af/population/22/16058766" | jq .
```

**Result**:
| Population | Samples | AC | AF |
|------------|---------|-----|--------|
| AFR (African) | 172 | 182 | 0.529 |
| AMR (American) | 201 | 228 | 0.567 |
| EAS (East Asian) | 350 | 414 | **0.591** |
| EUR (European) | 230 | 257 | 0.559 |
| SAS (South Asian) | 236 | 262 | 0.555 |

**Interpretation**: EAS shows the highest AF (59.1%) while AFR shows the lowest (52.9%). The ~6% difference between EAS and AFR may reflect population-specific selection pressure or genetic drift.

### Another variant: chr1:10177

```bash
curl -s -H "x-api-key: $API_KEY" "$BASE/af/population/1/10177" | jq .
```

| Population | Samples | AC | AF |
|------------|---------|-----|--------|
| AFR | 527 | 649 | **0.616** |
| AMR | 225 | 250 | 0.556 |
| EAS | 303 | 339 | 0.559 |
| EUR | 365 | 408 | 0.559 |
| SAS | 390 | 484 | **0.621** |

**Interpretation**: AFR and SAS have notably higher frequencies (~62%) compared to AMR/EAS/EUR (~56%). This ~6% gap could be relevant for studies examining population structure.

---

## 3. Rare Variant Discovery

**Goal**: Find low-frequency variants (AF 1-5%) on chromosome 22, useful for identifying potentially functional variants.

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/variants/22?af_min=0.01&af_max=0.05&limit=5" | jq .
```

**Result**:
| Variant ID | Position | Ref | Alt | AF |
|------------|----------|-----|-----|--------|
| rs41282363 | 51043617 | C | T | 0.0499 |
| rs10222219 | 51147539 | G | A | 0.0499 |
| rs7288074 | 51004943 | C | G | 0.0499 |
| rs79047750 | 51043635 | A | G | 0.0499 |
| rs78266797 | 51040537 | C | T | 0.0499 |

**Tip**: Adjust `af_min`/`af_max` for different frequency tiers:
- Ultra-rare: `af_max=0.001` (< 0.1%)
- Rare: `af_min=0.001&af_max=0.01` (0.1-1%)
- Low-frequency: `af_min=0.01&af_max=0.05` (1-5%)
- Common: `af_min=0.05` (> 5%)

### Common variants on chromosome 1

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/variants/1?af_min=0.4&af_max=0.6&limit=5" | jq .
```

| Variant ID | Position | Ref | Alt | AF |
|------------|----------|-----|-----|--------|
| rs1757143 | 228417531 | T | A | 0.600 |
| rs71164430 | 238620654 | T | TTTATA | 0.600 |
| rs4465197 | 237896627 | C | A | 0.600 |
| rs554744 | 225737632 | C | T | 0.600 |
| rs2793099 | 231874876 | G | A | 0.600 |

Note: rs71164430 is an INDEL (insertion of TTATA), not a SNP.

---

## 4. Disease Association: Diabetes vs Control

**Goal**: Compare allele frequencies between diabetic patients and healthy controls to identify potential disease-associated variants.

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/22/16058766" | jq .
```

**Result**:
| Group | Samples | AC | AF |
|-------|---------|------|--------|
| Case (diabetes=true) | 190 | 222 | **0.584** |
| Control | 999 | 1,121 | 0.561 |

**Interpretation**: The alternate allele is slightly more frequent in diabetics (58.4%) vs controls (56.1%), a difference of 2.3 percentage points. With only 190 cases, this difference is not statistically significant, but demonstrates the workflow.

### Same analysis on a different chromosome

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/1/10177?diabetes=true" | jq .
```

| Group | Samples | AC | AF |
|-------|---------|------|--------|
| Case (diabetes=true) | 298 | 342 | 0.574 |
| Control | 1,512 | 1,788 | **0.591** |

**Interpretation**: At chr1:10177 the pattern is reversed — controls have a higher AF than cases. This kind of bidirectional comparison across variants is typical in GWAS workflows.

---

## 5. Clinical Threshold: High HbA1c

**Goal**: Compare allele frequencies between patients with poorly controlled diabetes (HbA1c >= 8.6%) and all others.

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/22/16058766?hba1c_min=8.6" | jq .
```

**Result**:
| Group | Samples | AC | AF |
|-------|---------|-----|--------|
| Case (hba1c>=8.6) | 3 | 4 | **0.667** |
| Control | 1,186 | 1,339 | 0.565 |

**Interpretation**: The high-HbA1c group shows AF=66.7%, but with only 3 samples, this is not reliable. This demonstrates how the API handles extreme filtering — useful for power analysis to determine required cohort sizes.

### Opposite direction: Normal HbA1c

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/22/16058766?hba1c_max=5.5" | jq .
```

| Group | Samples | AC | AF |
|-------|---------|------|--------|
| Case (hba1c<=5.5) | 630 | 710 | 0.563 |
| Control | 559 | 633 | 0.566 |

**Interpretation**: With a larger cohort (630 samples), the frequencies are nearly identical (0.563 vs 0.566), suggesting this variant is not associated with HbA1c levels.

---

## 6. Age-Stratified Analysis

**Goal**: Check whether allele frequency differs by age group — potential indicator of survival bias or age-related selection.

### Elderly (age >= 60)

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/22/16058766?age_min=60" | jq .
```

| Group | Samples | AC | AF |
|-------|---------|-----|--------|
| Case (age>=60) | 434 | 496 | 0.571 |
| Control (age<60) | 755 | 847 | 0.561 |

### Young (age <= 40)

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/22/16058766?age_max=40" | jq .
```

| Group | Samples | AC | AF |
|-------|---------|------|--------|
| Case (age<=40) | 420 | 468 | 0.557 |
| Control (age>40) | 769 | 875 | 0.569 |

**Interpretation**: Minimal frequency difference across age groups (0.557-0.571), suggesting no age-related selection on this variant.

---

## 7. Obesity Analysis

**Goal**: Assess allele frequency difference in obese individuals (BMI >= 30).

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/22/16058766?bmi_min=30" | jq .
```

| Group | Samples | AC | AF |
|-------|---------|-----|--------|
| Case (bmi>=30) | 84 | 98 | **0.583** |
| Control | 1,105 | 1,245 | 0.563 |

**Interpretation**: Obese individuals show a 2.0% higher AF (58.3% vs 56.3%). The 84-sample case group provides moderate power for detection.

---

## 8. Compound Criteria: Obese Diabetics

**Goal**: Define a high-risk cohort using multiple conditions — both diabetic AND obese (BMI >= 30). This narrows the case group to identify variants enriched in metabolic syndrome.

```bash
curl -s -H "x-api-key: $API_KEY" \
  "$BASE/af/phenotype/22/16058766?diabetes=true&bmi_min=30" | jq .
```

**Result**:
| Group | Samples | AC | AF |
|-------|---------|-----|--------|
| Case (diabetes + BMI>=30) | 9 | 12 | **0.667** |
| Control | 1,180 | 1,331 | 0.564 |

**Interpretation**: The obese diabetic group shows a strikingly higher AF (66.7% vs 56.4%), a 10.3 percentage point difference. However, with only 9 samples in the case group, this may be a chance finding. In production, this workflow would be applied to larger cohorts.

---

## 9. Multi-Step Research Workflow

A typical research workflow chains multiple API calls to build a complete picture.

### Step 1: Identify the variant

```bash
curl -s -H "x-api-key: $API_KEY" "$BASE/variants/22/16058766" | jq '.data[0] | {variant_id, ref, alt, global_af}'
```
```json
{"variant_id": "rs3001810", "ref": "G", "alt": "A", "global_af": "0.268171"}
```

### Step 2: Check population distribution

```bash
curl -s -H "x-api-key: $API_KEY" "$BASE/af/population/22/16058766" | jq '.populations[] | {super_pop, af}'
```
```json
{"super_pop": "AFR", "af": "0.529"}
{"super_pop": "AMR", "af": "0.567"}
{"super_pop": "EAS", "af": "0.591"}
{"super_pop": "EUR", "af": "0.559"}
{"super_pop": "SAS", "af": "0.555"}
```

### Step 3: Test disease association

```bash
curl -s -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/16058766?diabetes=true" | jq '.groups[] | {cohort, af}'
```
```json
{"cohort": "Case(diabetes=true)", "af": "0.584"}
{"cohort": "Control", "af": "0.561"}
```

### Step 4: Refine with compound criteria

```bash
curl -s -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/16058766?diabetes=true&bmi_min=30" | jq '.groups[] | {cohort, n_samples, af}'
```
```json
{"cohort": "Case(diabetes=true, bmi>=30.0)", "n_samples": "9", "af": "0.667"}
{"cohort": "Control", "n_samples": "1180", "af": "0.564"}
```

### Summary Table

| Analysis | Case AF | Control AF | Delta | Case N |
|----------|---------|------------|-------|--------|
| Global | 0.268 | — | — | 2,504 |
| EAS vs AFR | 0.591 | 0.529 | +6.2% | 350 vs 172 |
| Diabetes | 0.584 | 0.561 | +2.3% | 190 |
| Obese | 0.583 | 0.563 | +2.0% | 84 |
| Obese + Diabetic | 0.667 | 0.564 | **+10.3%** | 9 |
| HbA1c >= 8.6 | 0.667 | 0.565 | +10.2% | 3 |

The pattern shows increasing frequency enrichment as criteria become more specific, though sample sizes decrease accordingly.

---

## 10. Available Phenotype Parameters

All parameters can be combined freely using AND logic:

| Parameter | Type | Description | Example |
|-----------|------|-------------|---------|
| `diabetes` | boolean | Diabetes diagnosis | `diabetes=true` |
| `hba1c_min` | float | HbA1c lower bound | `hba1c_min=6.5` |
| `hba1c_max` | float | HbA1c upper bound | `hba1c_max=5.5` |
| `bmi_min` | float | BMI lower bound | `bmi_min=30` |
| `bmi_max` | float | BMI upper bound | `bmi_max=18.5` |
| `age_min` | float | Age lower bound | `age_min=65` |
| `age_max` | float | Age upper bound | `age_max=30` |

### Combination examples

```bash
# Pre-diabetic: HbA1c 5.7-6.4, not yet diabetic
"$BASE/af/phenotype/22/16058766?hba1c_min=5.7&hba1c_max=6.4&diabetes=false"

# Young obese: age < 40 AND BMI >= 30
"$BASE/af/phenotype/22/16058766?age_max=40&bmi_min=30"

# Elderly diabetics: age >= 65 AND diabetes
"$BASE/af/phenotype/22/16058766?age_min=65&diabetes=true"

# Underweight elderly: BMI < 18.5 AND age >= 70
"$BASE/af/phenotype/22/16058766?bmi_max=18.5&age_min=70"
```

---

## Performance Notes

- **First call** (cache miss): 2-5 seconds (Athena query)
- **Repeat calls** (cache hit): ~20ms (~150x faster)
- Different query parameters create separate cache entries
- Cache TTL: 1 hour (data is static)
- Check `x-cache` response header: `Hit from cloudfront` = cached
