#!/usr/bin/env bash
set -euo pipefail

# Parallel chromosome loader with controlled concurrency
# Usage: ./16b_load_parallel.sh [MAX_PARALLEL]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="/home/ec2-user/tommo-proj/logs"
mkdir -p "${LOG_DIR}"

MAX_PARALLEL=${1:-2}

# All remaining chromosomes — resume handles partial data
CHROMOSOMES=(3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 X Y)

echo "=== Parallel chromosome loader ==="
echo "  Max parallel: ${MAX_PARALLEL}"
echo "  Chromosomes: ${CHROMOSOMES[*]}"
echo ""

PIDS=()
CHRS=()

wait_for_slot() {
    while [ ${#PIDS[@]} -ge ${MAX_PARALLEL} ]; do
        NEW_PIDS=()
        NEW_CHRS=()
        for i in "${!PIDS[@]}"; do
            if kill -0 "${PIDS[$i]}" 2>/dev/null; then
                NEW_PIDS+=("${PIDS[$i]}")
                NEW_CHRS+=("${CHRS[$i]}")
            else
                wait "${PIDS[$i]}" 2>/dev/null
                local rc=$?
                local chr="${CHRS[$i]}"
                local log="${LOG_DIR}/chr${chr}.log"
                if [ $rc -eq 0 ]; then
                    local vars=$(grep "Variants:" "${log}" 2>/dev/null | tail -1 | awk '{print $2}')
                    local mins=$(grep "Time:" "${log}" 2>/dev/null | tail -1 | awk -F'[()]' '{print $2}')
                    echo "[DONE]  chr${chr} — ${vars} variants, ${mins}"
                else
                    echo "[FAIL]  chr${chr} (exit ${rc}) — see ${log}"
                fi
            fi
        done
        PIDS=("${NEW_PIDS[@]+"${NEW_PIDS[@]}"}")
        CHRS=("${NEW_CHRS[@]+"${NEW_CHRS[@]}"}")
        if [ ${#PIDS[@]} -ge ${MAX_PARALLEL} ]; then
            sleep 5
        fi
    done
}

for CHR in "${CHROMOSOMES[@]}"; do
    wait_for_slot
    LOG="${LOG_DIR}/chr${CHR}.log"
    echo "[START] chr${CHR} at $(date '+%H:%M:%S')"
    PYTHONUNBUFFERED=1 python3.11 "${SCRIPT_DIR}/14_load_vcf.py" --chr "${CHR}" --resume > "${LOG}" 2>&1 &
    PIDS+=($!)
    CHRS+=("${CHR}")
done

# Wait for remaining
for i in "${!PIDS[@]}"; do
    wait "${PIDS[$i]}" 2>/dev/null
    rc=$?
    chr="${CHRS[$i]}"
    log="${LOG_DIR}/chr${chr}.log"
    if [ $rc -eq 0 ]; then
        vars=$(grep "Variants:" "${log}" 2>/dev/null | tail -1 | awk '{print $2}')
        mins=$(grep "Time:" "${log}" 2>/dev/null | tail -1 | awk -F'[()]' '{print $2}')
        echo "[DONE]  chr${chr} — ${vars} variants, ${mins}"
    else
        echo "[FAIL]  chr${chr} (exit ${rc}) — see ${log}"
    fi
done

echo ""
echo "=== Complete ==="
