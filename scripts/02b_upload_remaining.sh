#!/usr/bin/env bash
set -euo pipefail

BUCKET="tommo-poc-nrt"
REGION="ap-northeast-1"
BASE_URL="https://ftp-trace.ncbi.nih.gov/1000genomes/ftp/release/20130502"
S3_VCF="s3://${BUCKET}/raw/vcf"
S3_META="s3://${BUCKET}/raw/metadata"
MAX_PARALLEL=4
LOGDIR="/tmp/vcf_upload_logs"
mkdir -p "${LOGDIR}"

vcf_filename() {
  local chr="$1"
  case "${chr}" in
    X)  echo "ALL.chrX.phase3_shapeit2_mvncall_integrated_v1b.20130502.genotypes.vcf.gz" ;;
    Y)  echo "ALL.chrY.phase3_integrated_v1b.20130502.genotypes.vcf.gz" ;;
    *)  echo "ALL.chr${chr}.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz" ;;
  esac
}

upload_chr() {
  local chr="$1"
  local vcf tbi
  vcf=$(vcf_filename "${chr}")
  tbi="${vcf}.tbi"

  echo "[$(date +%H:%M:%S)] START chr${chr} VCF"
  if curl -sS --fail --retry 3 --retry-delay 5 "${BASE_URL}/${vcf}" \
    | aws s3 cp - "${S3_VCF}/${vcf}" --region "${REGION}" --expected-size 1073741824; then
    echo "[$(date +%H:%M:%S)] OK chr${chr} VCF"
  else
    echo "[$(date +%H:%M:%S)] FAILED chr${chr} VCF" >&2
    return 1
  fi

  echo "[$(date +%H:%M:%S)] START chr${chr} TBI"
  if curl -sS --fail --retry 3 --retry-delay 5 "${BASE_URL}/${tbi}" \
    | aws s3 cp - "${S3_VCF}/${tbi}" --region "${REGION}"; then
    echo "[$(date +%H:%M:%S)] OK chr${chr} TBI"
  else
    echo "[$(date +%H:%M:%S)] FAILED chr${chr} TBI" >&2
    return 1
  fi
}

echo "========================================"
echo " Phase B: Remaining chromosomes"
echo " Started: $(date)"
echo "========================================"

pids=()
running=0

for chr in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 X Y; do
  upload_chr "${chr}" > "${LOGDIR}/chr${chr}.log" 2>&1 &
  pids+=("$!:${chr}")
  running=$((running + 1))

  if [ "${running}" -ge "${MAX_PARALLEL}" ]; then
    wait -n 2>/dev/null || true
    running=$((running - 1))
  fi
done

# Wait for all and report
failed=0
for entry in "${pids[@]}"; do
  pid="${entry%%:*}"
  chr="${entry##*:}"
  if wait "${pid}"; then
    echo "DONE: chr${chr}"
  else
    echo "FAILED: chr${chr}" >&2
    cat "${LOGDIR}/chr${chr}.log" >&2
    failed=$((failed + 1))
  fi
done

echo ""
echo "========================================"
echo " Phase C: Metadata"
echo "========================================"

for f in \
  "integrated_call_samples_v3.20130502.ALL.panel" \
  "integrated_call_samples.20130502.ALL.ped" \
  "README_phase3_callset_20150220" \
  "README_known_issues_20150813" \
  "README_phase3_chrY_calls_20141104" \
  "README_vcf_info_annotation.20141104"
do
  echo "[$(date +%H:%M:%S)] Uploading ${f} ..."
  curl -sS --fail --retry 3 --retry-delay 5 "${BASE_URL}/${f}" \
    | aws s3 cp - "${S3_META}/${f}" --region "${REGION}"
  echo "[$(date +%H:%M:%S)] OK: ${f}"
done

echo ""
echo "========================================"
echo " All uploads complete: $(date)"
echo " Failed: ${failed}"
echo "========================================"
exit "${failed}"
