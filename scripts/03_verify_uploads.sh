#!/usr/bin/env bash
set -euo pipefail

BUCKET="tommo-poc-nrt"
REGION="ap-northeast-1"
S3_RAW="s3://${BUCKET}/raw"

echo "========================================"
echo " Verifying S3 uploads"
echo " $(date)"
echo "========================================"

# 1. List all objects with sizes
echo ""
echo "--- All objects in raw/ ---"
aws s3 ls --summarize --recursive "${S3_RAW}/" --region "${REGION}"

# 2. Count VCF and TBI files
echo ""
echo "--- File counts ---"
vcf_count=$(aws s3 ls "${S3_RAW}/vcf/" --region "${REGION}" | grep -c '\.vcf\.gz$' || true)
tbi_count=$(aws s3 ls "${S3_RAW}/vcf/" --region "${REGION}" | grep -c '\.vcf\.gz\.tbi$' || true)
meta_count=$(aws s3 ls "${S3_RAW}/metadata/" --region "${REGION}" | wc -l || true)

echo "VCF files: ${vcf_count}/24"
echo "TBI files: ${tbi_count}/24"
echo "Metadata files: ${meta_count}"

# 3. Check each chromosome
echo ""
echo "--- Per-chromosome check ---"
PASS=0
FAIL=0
for chr in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 X Y; do
  vcf_exists=$(aws s3 ls "${S3_RAW}/vcf/ALL.chr${chr}." --region "${REGION}" | grep -c '\.vcf\.gz$' || true)
  tbi_exists=$(aws s3 ls "${S3_RAW}/vcf/ALL.chr${chr}." --region "${REGION}" | grep -c '\.tbi$' || true)
  if [ "${vcf_exists}" -ge 1 ] && [ "${tbi_exists}" -ge 1 ]; then
    size=$(aws s3 ls "${S3_RAW}/vcf/ALL.chr${chr}." --region "${REGION}" | grep '\.vcf\.gz$' | awk '{print $3}')
    echo "chr${chr}: OK (VCF=${size} bytes)"
    PASS=$((PASS + 1))
  else
    echo "chr${chr}: MISSING (vcf=${vcf_exists}, tbi=${tbi_exists})"
    FAIL=$((FAIL + 1))
  fi
done

# 4. Spot-check chr22 header
echo ""
echo "--- chr22 VCF header check ---"
header=$(aws s3 cp "${S3_RAW}/vcf/ALL.chr22.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz" - --region "${REGION}" 2>/dev/null | zcat 2>/dev/null | head -3 || true)
if echo "${header}" | grep -q "##fileformat=VCF"; then
  echo "PASS: Valid VCF header"
  echo "${header}"
else
  echo "FAIL: Invalid VCF header"
fi

echo ""
echo "========================================"
echo " Results: ${PASS}/24 chromosomes OK, ${FAIL} missing"
echo "========================================"
