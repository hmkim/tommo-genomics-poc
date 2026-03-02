#!/usr/bin/env bash
set -euo pipefail

BUCKET="tommo-poc-nrt"
REGION="ap-northeast-1"
BASE_URL="https://ftp-trace.ncbi.nih.gov/1000genomes/ftp/release/20130502"
S3_VCF="s3://${BUCKET}/raw/vcf"
S3_META="s3://${BUCKET}/raw/metadata"
MAX_PARALLEL=4

# --- File lists ---
# Autosomes (chr1-22): consistent naming
AUTOSOMES=(1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22)

vcf_filename() {
  local chr="$1"
  case "${chr}" in
    X)  echo "ALL.chrX.phase3_shapeit2_mvncall_integrated_v1b.20130502.genotypes.vcf.gz" ;;
    Y)  echo "ALL.chrY.phase3_integrated_v1b.20130502.genotypes.vcf.gz" ;;
    *)  echo "ALL.chr${chr}.phase3_shapeit2_mvncall_integrated_v5a.20130502.genotypes.vcf.gz" ;;
  esac
}

METADATA_FILES=(
  "integrated_call_samples_v3.20130502.ALL.panel"
  "integrated_call_samples.20130502.ALL.ped"
  "README_phase3_callset_20150220"
  "README_known_issues_20150813"
  "README_phase3_chrY_calls_20141104"
  "README_vcf_info_annotation.20141104"
)

# --- Helper: stream one file from FTP to S3 ---
stream_to_s3() {
  local url="$1"
  local s3_dest="$2"
  local filename
  filename=$(basename "${s3_dest}")

  echo "[$(date +%H:%M:%S)] Uploading ${filename} ..."
  if curl -sS --fail --retry 3 --retry-delay 5 "${url}" \
    | aws s3 cp - "${s3_dest}" --region "${REGION}" --expected-size 1073741824; then
    echo "[$(date +%H:%M:%S)] OK: ${filename}"
  else
    echo "[$(date +%H:%M:%S)] FAILED: ${filename}" >&2
    return 1
  fi
}

# --- Helper: upload VCF + TBI for one chromosome ---
upload_chr() {
  local chr="$1"
  local vcf
  vcf=$(vcf_filename "${chr}")
  local tbi="${vcf}.tbi"

  stream_to_s3 "${BASE_URL}/${vcf}" "${S3_VCF}/${vcf}"
  stream_to_s3 "${BASE_URL}/${tbi}" "${S3_VCF}/${tbi}"
}

# --- Phase A: chr22 smoke test ---
phase_a() {
  echo "=== Phase A: chr22 smoke test ==="
  upload_chr 22
  echo "=== Phase A complete ==="
}

# --- Phase B: remaining chromosomes (parallel) ---
phase_b() {
  echo "=== Phase B: remaining chromosomes ==="
  local pids=()
  local running=0

  for chr in "${AUTOSOMES[@]}" X Y; do
    [ "${chr}" = "22" ] && continue  # already done in Phase A

    upload_chr "${chr}" &
    pids+=($!)
    running=$((running + 1))

    if [ "${running}" -ge "${MAX_PARALLEL}" ]; then
      wait -n || true
      running=$((running - 1))
    fi
  done

  # Wait for all remaining
  for pid in "${pids[@]}"; do
    wait "${pid}" || echo "WARNING: PID ${pid} failed" >&2
  done
  echo "=== Phase B complete ==="
}

# --- Phase C: metadata ---
phase_c() {
  echo "=== Phase C: metadata ==="
  for f in "${METADATA_FILES[@]}"; do
    stream_to_s3 "${BASE_URL}/${f}" "${S3_META}/${f}"
  done
  echo "=== Phase C complete ==="
}

# --- Main ---
echo "========================================"
echo " 1000 Genomes Phase 3 → S3 Upload"
echo " Bucket: ${BUCKET} | Region: ${REGION}"
echo " Started: $(date)"
echo "========================================"

phase_a
phase_b
phase_c

echo "========================================"
echo " All uploads complete: $(date)"
echo "========================================"
