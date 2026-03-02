#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="/home/ec2-user/tommo-proj/logs"
mkdir -p "${LOG_DIR}"

# Chromosomes to load (chr22 already done in smoke test)
CHROMOSOMES=(1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 X Y)

echo "=== Loading all remaining chromosomes ==="
echo "  Log directory: ${LOG_DIR}"
echo "  Chromosomes: ${CHROMOSOMES[*]}"
echo ""

TOTAL=${#CHROMOSOMES[@]}
DONE=0
FAILED=0

for CHR in "${CHROMOSOMES[@]}"; do
    DONE=$((DONE + 1))
    LOG="${LOG_DIR}/chr${CHR}.log"
    echo "[${DONE}/${TOTAL}] chr${CHR} — started at $(date '+%H:%M:%S')"

    if PYTHONUNBUFFERED=1 python3.11 "${SCRIPT_DIR}/14_load_vcf.py" --chr "${CHR}" --resume > "${LOG}" 2>&1; then
        # Extract summary from log
        VARS=$(grep "Variants:" "${LOG}" | tail -1 | awk '{print $2}')
        MINS=$(grep "Time:" "${LOG}" | tail -1 | awk -F'[()]' '{print $2}')
        echo "  OK — ${VARS} variants, ${MINS}"
    else
        echo "  FAILED — see ${LOG}"
        FAILED=$((FAILED + 1))
    fi
done

echo ""
echo "=== All chromosomes done ==="
echo "  Completed: $((DONE - FAILED))/${TOTAL}"
if [ "${FAILED}" -gt 0 ]; then
    echo "  Failed: ${FAILED}"
    echo "  Check logs in ${LOG_DIR}/"
fi
