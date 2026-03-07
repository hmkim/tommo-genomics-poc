# 데이터 최적화: Phenotype 기반 쿼리

커스텀 phenotype case/control 대립유전자 빈도(AF) 비교를 낮은 지연 시간과 최소 비용으로 지원하기 위한 데이터 모델 및 S3 Tables (Iceberg) 스토리지 최적화 상세 기술.

---

## 쿼리 패턴

Phenotype 계층화 쿼리는 다음 질문에 답합니다: *"변이 X의 대립유전자 빈도가 케이스 그룹(예: 당뇨, 비만)과 나머지 그룹에서 어떻게 다른가?"*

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

이 쿼리는 **3가지 핵심 최적화**를 활용합니다: 파티션 프루닝, 스파스 저장, 소규모 테이블 브로드캐스트 JOIN.

---

## 테이블 설계: 4-테이블 스타 스키마

```
                 ┌──────────────┐
                 │   variants   │  89.6M 행, ~1 GB
                 │ (chrom, pos) │  chrom 파티셔닝
                 └──────────────┘
                        │
                   1 변이 : N 유전형
                        │
                        v
┌───────────┐    ┌──────────────┐    ┌──────────────┐
│  samples  │◄───│  genotypes   │───►│ phenotypes   │
│  2,504    │    │  ~16B 행     │    │  2,504       │
│           │    │  ~26 GB      │    │              │
│ sample_id │    │ (chrom, pos, │    │ sample_id    │
│ pop       │    │  sample_id)  │    │ hba1c        │
│ super_pop │    │ chrom 파티셔닝│    │ diabetes     │
│ gender    │    │              │    │ bmi          │
└───────────┘    └──────────────┘    │ age          │
                                     └──────────────┘
```

**왜 비정규화 단일 테이블이 아닌 분리된 테이블인가?**

| 방식 | 스토리지 | 유연성 |
|------|---------|--------|
| 비정규화 (genotypes + phenotypes 통합) | ~26 GB × 2 (유전형 행마다 phenotype 컬럼 중복) | 스키마 변경 시 ~16B 행 전체 재작성 필요 |
| **정규화 (쿼리 시점 JOIN)** | **26 GB + 0.001 GB** | **genotypes 테이블 변경 없이 phenotype 컬럼 추가/변경 가능** |

phenotypes 테이블은 2,504행(~50 KB)에 불과합니다. 새로운 phenotype 컬럼(예: 흡연 여부, 혈압)을 추가할 때 이 작은 테이블만 업데이트하면 됩니다 — 26 GB genotypes 테이블 재작성 불필요.

---

## 최적화 1: `chrom` 파티션 프루닝

`variants`와 `genotypes` 테이블 모두 Iceberg identity 파티셔닝으로 염색체별 파티션됩니다.

```
genotypes 테이블 (전체 26 GB)
├── chrom=1/    (1.4 GB, 856M 행)
├── chrom=2/    (1.3 GB, 905M 행)
├── ...
├── chrom=22/   (236 MB, 149M 행)
├── chrom=X/    (6.5 GB, 4.3B 행)
└── chrom=Y/    (120 MB, 76M 행)
```

쿼리에서 `WHERE g.chrom = '22'` 지정 시:

```
EXPLAIN 출력 (간략화):
  - TableScan: genotypes
    - 파티션 필터: chrom = '22'
    - 스캔 파일: 3-4개 (전체 86개 중)
    - 스캔 데이터: 236 MB (전체 26 GB 중)
    → 99% 데이터 건너뜀
```

**효과**: chr22 포인트 쿼리는 26 GB 대신 **236 MB**만 스캔합니다. chr22 쿼리(~3초)와 chr1 쿼리(~3.5초)의 성능이 비슷한 이유 — chr1이 6배 크더라도 Iceberg 메타데이터가 Athena에게 읽어야 할 파일을 정확히 알려줍니다.

### Iceberg 파티션 프루닝 동작 방식

```
쿼리: WHERE chrom = '22' AND pos = 16058766
                    │
                    v
         Iceberg manifest list
         (전체 manifest 파일 목록)
                    │
                    v
         Manifest 파일 필터링
         ┌─ manifest-1: chrom=1  → 건너뜀
         ├─ manifest-2: chrom=2  → 건너뜀
         ├─ ...
         ├─ manifest-22: chrom=22 → 읽기
         │   ├─ file-a.parquet (pos 범위: 16000000-17000000) → 읽기
         │   ├─ file-b.parquet (pos 범위: 20000000-21000000) → 건너뜀 (min/max)
         │   └─ file-c.parquet (pos 범위: 50000000-51200000) → 건너뜀 (min/max)
         └─ manifest-23: chrom=X → 건너뜀
```

2단계 필터링:
1. **파티션 프루닝**: Iceberg 메타데이터로 매칭되지 않는 파티션을 데이터 파일 읽기 없이 제거
2. **Min/max 컬럼 통계**: 매칭된 파티션 내에서 Parquet 컬럼 통계를 사용해 `pos` 범위가 겹치지 않는 파일 건너뜀

---

## 최적화 2: 스파스 Tall 포맷 (0|0 제외)

genotypes 테이블은 **비참조(non-reference)** 유전형만 저장합니다. 동형접합 참조(0|0)는 제외됩니다.

### 스토리지 효과

| 포맷 | 행 수 | 예상 크기 |
|------|------|----------|
| Dense (전체 유전형) | 89.6M 변이 × 2,504 샘플 = **224B 행** | ~300 GB |
| **Sparse (비참조만)** | **~16B 행** | **~26 GB** |

**93% 절감** — 스토리지와 스캔량 모두.

### AF 계산에서 이것이 작동하는 이유

대립유전자 빈도 = (대체 대립유전자 수) / (유전형 분석된 전체 대립유전자 수)

```
chr22:16058766 특정 변이의 경우:
  - 전체 샘플: 2,504 → AN (allele number) = 5,008
  - 저장된 비참조 유전형: ~1,189 샘플
  - 0|0 유전형 (제외됨): ~1,315 샘플 → 대체 대립유전자 수 기여 = 0

  AF = SUM(비참조의 allele_count) / AN
     = SUM(비참조의 allele_count) / 5,008
```

0|0 샘플은 `SUM(allele_count)`에 0을 기여하므로, 이들을 제외해도 분자가 변하지 않습니다. 분모(AN)는 genotype 행 수가 아닌 `variants` 테이블에서 가져옵니다.

**phenotype 계층화** 쿼리에서도 동일하게 작동 — 변이 위치당 전체 2,504가 아닌 ~1,189개 비참조 유전형 행만 처리하면 됩니다.

```
chr22:16058766 phenotype 쿼리 데이터 흐름:

  genotypes (chrom='22', pos=16058766)
  → ~1,189 행 (비참조 샘플만)
       │
       JOIN phenotypes (2,504 행, ~50 KB)
       │
       → ~1,189 조인된 행
       │
       GROUP BY CASE WHEN diabetes=true THEN 'Case' ELSE 'Control'
       │
       → 2개 결과 행: Case(n=190, af=0.584), Control(n=999, af=0.561)
```

---

## 최적화 3: 소규모 테이블 브로드캐스트 JOIN

phenotype 계층화 쿼리는 `genotypes`(대규모)와 `phenotypes`(소규모)를 조인합니다:

```sql
FROM genotypes g
JOIN phenotypes p ON g.sample_id = p.sample_id
WHERE g.chrom = '22' AND g.pos = 16058766
```

### 이 JOIN이 효율적인 이유

| 테이블 | JOIN 시 행 수 | 메모리 크기 |
|--------|-------------|------------|
| genotypes (파티션 + 위치 필터 후) | ~1,189 | ~50 KB |
| phenotypes | 2,504 | ~50 KB |

필터링 후 양쪽 모두 매우 작습니다. Athena 쿼리 엔진(Trino 기반)의 처리 과정:

1. **genotypes 스캔**: 파티션 프루닝(chrom=22) + 행 필터링(pos=16058766) → ~1,189행
2. **phenotypes 로드**: 2,504행(~50 KB) 전체 스캔 → 해시 테이블로 메모리 적재
3. **해시 JOIN**: 유전형 행당 O(1) 조회 → ~1,189회 해시 조회
4. **집계**: GROUP BY cohort → 2개 출력 행

총 스캔 데이터: **~0.6 MB** (genotypes 파티션 메타데이터 + 매칭 행 + 전체 phenotypes 테이블).

```
비용: $0.00005/쿼리 (Athena 최소 과금 단위 10 MB)
```

---

## 최적화 4: S3 Tables 자동 컴팩션

ETL은 10,000건 이상의 배치 추가(VCF 라인별 배치)로 데이터를 로드했습니다. 컴팩션 없이는 수천 개의 소규모 파일이 생성되어:
- 느린 메타데이터 파싱
- 과도한 S3 LIST/GET 요청
- 저조한 스캔 성능

**S3 Tables가 자동으로 컴팩션**하여 최적 크기 파일로 통합합니다:

| 테이블 | 컴팩션 전 (추가) | 컴팩션 후 | 평균 파일 크기 |
|--------|----------------|----------|-------------|
| variants | ~10,000 파일 | **57 파일** | 17 MB |
| genotypes | ~10,000 파일 | **86 파일** | 318 MB |

S3 Tables 관리형 유지보수를 통해 자동으로 수행 — `OPTIMIZE`나 `VACUUM` 불필요.

### 컴팩션이 쿼리 성능에 미치는 영향

| 시나리오 | 소규모 파일 (미컴팩션) | 컴팩션 완료 |
|----------|---------------------|-----------|
| 파일 열기 오버헤드 | 10,000 × S3 GET | 3-4 × S3 GET |
| 메타데이터 파싱 | 수 초 | 밀리초 |
| 파티션 프루닝 | 전체 manifest 스캔 | 소수 manifest 스캔 |
| **포인트 쿼리 시간** | **10-30초 (추정)** | **3-5초 (측정)** |

S3 Tables는 **스냅샷 만료**도 관리합니다 (테이블당 ~10K 스냅샷 자동 만료). 시간이 지나도 메타데이터 비대화를 방지합니다.

---

## 최적화 5: 스키마 변경 없는 유연한 Phenotype 기준

API는 쿼리 파라미터를 통해 임의의 phenotype 조합을 지원합니다:

```
/af/phenotype/{chrom}/{pos}?diabetes=true&bmi_min=30&age_min=60
```

이는 동적으로 생성되는 SQL `CASE WHEN` 절로 변환됩니다:

```sql
CASE WHEN p.diabetes = true AND p.bmi >= 30.0 AND p.age >= 60.0
     THEN 'Case(diabetes=true, bmi>=30.0, age>=60.0)'
     ELSE 'Control'
END
```

**이것이 효율적인 이유**:
- phenotype 필터는 JOIN **이후**에 적용 — 스캔되는 데이터 파일은 변하지 않음
- 새로운 phenotype 기준 추가(예: `hba1c_min=8.6`)는 SQL WHERE절만 변경
- 기저 Iceberg 테이블 구조는 그대로 유지
- **phenotype 복잡도와 관계없이 동일한 $0.00005 비용**

```
아래 모든 쿼리가 동일한 ~0.6 MB를 스캔합니다:
  ?diabetes=true                          → 0.6 MB, $0.00005
  ?diabetes=true&bmi_min=30               → 0.6 MB, $0.00005
  ?diabetes=true&bmi_min=30&age_min=60    → 0.6 MB, $0.00005
  ?hba1c_min=5.7&hba1c_max=6.4           → 0.6 MB, $0.00005
```

---

## 엔드투엔드 데이터 흐름 요약

```
API 요청: /af/phenotype/22/16058766?diabetes=true&bmi_min=30
                    │
                    v
            ┌── 입력 검증 ─────────┐
            │ chrom: "22" ✓        │
            │ pos: 16058766 ✓      │
            │ diabetes: bool ✓     │
            │ bmi_min: float ✓     │
            └──────────┬───────────┘
                       │
                       v
            ┌── SQL 생성 ──────────┐
            │ build_phenotype_af() │
            │ 검증된 파라미터      │
            │ → SQL 문자열         │
            └──────────┬───────────┘
                       │
                       v
            ┌── Athena 실행 ───────────────────────────────┐
            │                                              │
            │  1. 파티션 프루닝: chrom='22'                  │
            │     26 GB → 236 MB (99% 건너뜀)               │
            │                                              │
            │  2. 행 필터: pos=16058766                      │
            │     236 MB → ~50 KB (~1,189 유전형 행)         │
            │     (Parquet min/max 통계로 대부분 파일 건너뜀)  │
            │                                              │
            │  3. JOIN phenotypes (2,504행, ~50 KB)          │
            │     메모리 내 해시 조인                         │
            │                                              │
            │  4. CASE WHEN diabetes=true AND bmi>=30.0      │
            │     GROUP BY cohort → 2행                      │
            │                                              │
            │  총 스캔: ~0.6 MB                              │
            │  비용: $0.00005                                │
            │  시간: 3-5초                                    │
            └──────────────────────────┬───────────────────┘
                                       │
                                       v
            ┌── CloudFront 캐시 ───────┐
            │ 캐시 키: path + params   │
            │ TTL: 3600초              │
            │ 다음 히트: ~20ms         │
            └──────────────────────────┘
```

---

## 비용 및 성능 요약

| 항목 | 값 |
|------|------|
| 스토리지 (genotypes) | 26 GB (dense 대비 93% 절감) |
| 스토리지 (phenotypes) | ~50 KB (2,504행) |
| phenotype 쿼리당 스캔 데이터 | ~0.6 MB |
| Athena 쿼리당 비용 | $0.00005 (최소 10 MB) |
| 쿼리 지연 시간 (미캐시) | 3-5초 |
| 쿼리 지연 시간 (캐시) | ~20 ms |
| phenotype 기준 조합 | 무제한 (스키마 변경 불필요) |
| 월 비용 (1K 쿼리/일) | ~$1.50 (Athena) + $0.69 (스토리지) |
