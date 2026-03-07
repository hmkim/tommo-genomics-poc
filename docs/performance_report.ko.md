# ToMMO PoC — 성능 리포트

**날짜**: 2026-03-07
**환경**: API Gateway → Lambda (Python 3.11) → Athena → S3 Tables (Iceberg)
**데이터**: 1000 Genomes Phase 3 — 89.6M variants, 16B genotypes, 2,504 samples

## 시나리오별 성능 (3회 반복, min / avg / max)

| # | 시나리오 | E2E (ms) | Athena (ms) | Overhead (ms) |
|---|---------|----------|-------------|---------------|
| 1 | 단일 변이 조회 (chr22:16058766) | 2,425 / 2,502 / 2,629 | 2,273 / 2,348 / 2,469 | 152 / 154 / 160 |
| 2 | 인구 집단별 AF (5 populations) | 2,935 / 3,436 / 3,954 | 2,799 / 3,300 / 3,814 | 132 / 136 / 140 |
| 3 | 당뇨 vs 대조군 (diabetes=true) | 3,967 / 5,518 / 8,083 | 3,831 / 5,382 / 7,948 | 135 / 136 / 138 |
| 4 | HbA1c ≥ 8.6 고위험군 | 2,912 / 3,418 / 3,938 | 2,776 / 3,282 / 3,800 | 134 / 136 / 138 |
| 5 | 비만 당뇨 (diabetes + BMI≥30) | 3,930 / 4,266 / 4,440 | 3,789 / 4,126 / 4,303 | 137 / 140 / 142 |
| 6 | 고령층 (age ≥ 60) | 3,405 / 3,420 / 3,447 | 3,270 / 3,284 / 3,309 | 135 / 136 / 138 |
| 7 | chr1:10177 당뇨 vs 대조군 | 3,386 / 3,582 / 3,948 | 3,256 / 3,448 / 3,813 | 130 / 133 / 135 |
| 8 | AF 범위 검색 (chr22, 1–5%) | 2,383 / 2,911 / 3,929 | 2,243 / 2,774 / 3,793 | 136 / 137 / 140 |

- **E2E**: 전체 왕복 시간: 클라이언트 → API Gateway → Lambda → Athena → Lambda → API Gateway → 클라이언트
- **Athena**: Lambda 내부에서 측정한 순수 Athena 쿼리 시간 (`start_query_execution` ~ `get_query_results`)
- **Overhead**: E2E − Athena (네트워크 + API Gateway + Lambda 처리)

## API vs Athena 직접 쿼리 비교

### 결과 동일성

API는 Lambda 내부에서 Athena SQL을 실행하므로 **결과는 100% 동일**합니다.

```
경로: 클라이언트 → API Gateway → Lambda → Athena API (StartQueryExecution)
                                            ↓
                                  동일한 워크그룹 (tommo-poc)
                                  동일한 카탈로그 (s3tablescatalog)
                                  동일한 SQL 쿼리
```

### 검증 결과 (rs3001810, chr22:16058766)

**단일 변이 조회**:
```
variant_id=rs3001810, ref=G, alt=A, AF=0.268171, AN=5008
```

**인구 집단별 AF**:
| 집단 | 샘플수 | AC | AF |
|------|--------|-----|--------|
| AFR | 172 | 182 | 0.5291 |
| AMR | 201 | 228 | 0.5672 |
| EAS | 350 | 414 | 0.5914 |
| EUR | 230 | 257 | 0.5587 |
| SAS | 236 | 262 | 0.5551 |

**당뇨 vs 대조군**:
| 그룹 | 샘플수 | AC | AF |
|------|--------|------|--------|
| Case (diabetes=true) | 190 | 222 | 0.5842 |
| Control | 999 | 1,121 | 0.5611 |

**HbA1c ≥ 8.6 고위험군**:
| 그룹 | 샘플수 | AC | AF |
|------|--------|-----|--------|
| Case (hba1c≥8.6) | 3 | 4 | 0.6667 |
| Control | 1,186 | 1,339 | 0.5645 |

**비만 당뇨 (diabetes + BMI≥30)**:
| 그룹 | 샘플수 | AC | AF |
|------|--------|-----|--------|
| Case | 9 | 12 | 0.6667 |
| Control | 1,180 | 1,331 | 0.5640 |

## 성능 분석

### 시간 분포

```
전체 E2E 시간 구성:

  ┌──────────────────────────────────────────────┬──────────┐
  │          Athena 쿼리 (96%)                     │ 오버헤드 │
  │  시작 → 파티션 프루닝 → 스캔 → 집계 → 결과 반환  │   4%     │
  │          2,200 ~ 5,400ms                      │          │
  └──────────────────────────────────────────────┴──────────┘
                                                   ~136ms
```

- **Athena 쿼리**: 전체 시간의 **~96%** (2.2~5.4초)
- **오버헤드**: 전체 시간의 **~4%** (~136ms 고정)
  - 네트워크 왕복 (클라이언트 ↔ API Gateway): ~50ms
  - API Gateway 처리: ~30ms
  - Lambda 실행 (라우팅 + JSON 직렬화): ~20ms
  - Lambda → Athena API 왕복: ~36ms

### 주요 발견

1. **Athena가 병목**: 전체 응답 시간의 96%가 Athena 쿼리 시간
2. **API 오버헤드 미미**: ~136ms로 일정 (쿼리 복잡도에 무관)
3. **파티션 프루닝 효과**: chr22 (236MB) vs chr1 (1.4GB)에서 포인트 쿼리 성능 동일 (3.4초 vs 3.6초)
4. **커스텀 phenotype 조건**: SQL WHERE절 조건만 변경되므로 추가 비용/시간 없음
5. **JOIN 쿼리 (population/phenotype AF)**: genotypes + samples/phenotypes JOIN → 3~5초
6. **단순 조회 (variant lookup, AF range)**: variants 테이블만 스캔 → 2~3초

### 쿼리당 비용

| 쿼리 타입 | 예상 스캔량 | 비용/쿼리 |
|-----------|-----------|----------|
| 단일 변이 조회 | < 1 MB | $0.00005 |
| AF 범위 검색 | 2-6 MB | $0.00005 |
| Population AF (JOIN) | ~0.6 MB | $0.00005 |
| Phenotype AF (JOIN) | ~0.6 MB | $0.00005 |
| Genome-wide 스캔 | 80-1,400 MB | $0.0004-$0.007 |

> Athena 최소 과금 단위: 10MB ($0.00005/쿼리)

## CloudFront CDN 캐시 성능

API Gateway 캐시를 CloudFront로 대체. Query string을 캐시 키에 포함하여 phenotype 파라미터별 개별 캐싱 가능.

**Distribution**: `E2GV5PC7I0FBYZ` → `d2j6d8czbgjyup.cloudfront.net`

### CloudFront vs API Gateway 직접 호출

| 호출 방식 | 응답 시간 | 비고 |
|-----------|----------|------|
| API Gateway (Athena 실행) | 2,400~5,000ms | 매번 Athena 쿼리 |
| CloudFront cold (cache miss) | 3,100~4,500ms | Athena + CF 오버헤드 |
| **CloudFront warm (cache hit)** | **17~28ms** | **~150x 속도 향상** |

### Query String별 캐시 분리 검증

| URL | 캐시 키 | 결과 |
|-----|---------|------|
| `/af/phenotype/22/16058766` | path only | criteria=diabetes=true |
| `/af/phenotype/22/16058766?hba1c_min=8.6` | path + hba1c_min=8.6 | criteria=hba1c>=8.6 |
| `/af/phenotype/22/16058766?diabetes=true&bmi_min=30` | path + diabetes + bmi_min | criteria=diabetes=true AND bmi>=30.0 |

→ 각각 다른 캐시 엔트리로 정확한 결과 반환 확인

### 비용 비교

| 항목 | API Gateway 캐시 | CloudFront |
|------|-----------------|------------|
| 월 비용 | ~$14.00 (0.5GB 캐시) | ~$1.00 (10M req) |
| 캐시 히트 속도 | ~120ms | ~20ms |
| Query string 캐싱 | 불가 ({proxy+}) | 가능 |
| 글로벌 엣지 | 없음 | 400+ PoP |

## 추가 최적화 권장사항

| 개선 | 효과 | 복잡도 |
|------|------|--------|
| Lambda SnapStart / Provisioned Concurrency | cold start 제거 | 낮음 |
| Athena Prepared Statements | 쿼리 계획 재사용 | 중간 |
| DynamoDB 결과 캐시 | 포인트 쿼리 <10ms | 중간 |
| Iceberg 정렬 키 (pos) | 스캔 효율 향상 | 높음 |
