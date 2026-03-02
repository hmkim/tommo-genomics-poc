#!/usr/bin/env bash
set -euo pipefail

# Simple 2-at-a-time chromosome loader
# Launches pairs and waits for both before starting next pair

# Use EC2 instance role (unset SSO session creds)
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="/home/ec2-user/tommo-proj/logs"
mkdir -p "${LOG_DIR}"

load_one() {
    local CHR=$1
    local LOG="${LOG_DIR}/chr${CHR}.log"
    PYTHONUNBUFFERED=1 python3.11 "${SCRIPT_DIR}/14_load_vcf.py" --chr "${CHR}" --resume > "${LOG}" 2>&1
    local rc=$?
    if [ $rc -eq 0 ]; then
        local vars=$(grep "Variants:" "${LOG}" | tail -1 | awk '{print $2}')
        local mins=$(grep "Time:" "${LOG}" | tail -1 | awk -F'[()]' '{print $2}')
        echo "[DONE]  chr${CHR} — ${vars} variants, ${mins}"
    else
        echo "[FAIL]  chr${CHR} (exit ${rc})"
    fi
    return $rc
}

# Pairs of chromosomes to load together
PAIRS=(
    "3 4"
    "5 6"
    "7 8"
    "9 10"
    "11 12"
    "13 14"
    "15 16"
    "17 18"
    "19 20"
    "21 X"
    "Y"
)

echo "=== 2-parallel chromosome loader ==="
echo "  $(date)"
echo ""

for pair in "${PAIRS[@]}"; do
    read -ra CHRS <<< "$pair"

    PIDS=()
    for CHR in "${CHRS[@]}"; do
        echo "[START] chr${CHR} at $(date '+%H:%M:%S')"
        load_one "${CHR}" &
        PIDS+=($!)
    done

    # Wait for this pair to finish
    for pid in "${PIDS[@]}"; do
        wait "$pid" 2>/dev/null || true
    done
    echo ""
done

echo "=== All done at $(date) ==="
