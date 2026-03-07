#!/bin/bash
# scripts/23_test_api.sh
# Tests API key auth, endpoints, custom phenotype criteria, and caching
#
# Usage: bash scripts/23_test_api.sh
#   or:  TOMMO_API_KEY=xxx bash scripts/23_test_api.sh

set -euo pipefail

REGION=ap-northeast-1
API_ID=1o1k4f1gv2
STAGE=v1
BASE="https://${API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}"

# Load API key
if [ -n "${TOMMO_API_KEY:-}" ]; then
  API_KEY="$TOMMO_API_KEY"
elif [ -f /tmp/tommo-api-key.txt ]; then
  API_KEY=$(cat /tmp/tommo-api-key.txt)
else
  echo "ERROR: No API key found. Set TOMMO_API_KEY or run scripts/22_create_api_gateway.sh first."
  exit 1
fi

PASS=0
FAIL=0

check() {
  local desc="$1" expected_code="$2" actual_code="$3"
  if [ "$actual_code" = "$expected_code" ]; then
    echo "  PASS  $desc (HTTP $actual_code)"
    PASS=$((PASS + 1))
  else
    echo "  FAIL  $desc (expected $expected_code, got $actual_code)"
    FAIL=$((FAIL + 1))
  fi
}

echo "============================================"
echo " Testing tommo-poc-api"
echo " Base: $BASE"
echo " Key:  ${API_KEY:0:8}..."
echo "============================================"

# --- Auth Tests ---
echo ""
echo "--- Auth Tests ---"

CODE=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/health")
check "/health (no key) → 200" "200" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/variants/22/16058766")
check "/variants/22/16058766 (no key) → 403" "403" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/af/population/22/16058766")
check "/af/population (no key) → 403" "403" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/health")
check "/health (with key) → 200" "200" "$CODE"

# --- Endpoint Tests ---
echo ""
echo "--- Endpoint Tests (with API key) ---"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/variants/22/16058766")
check "GET /variants/22/16058766" "200" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/variants/22?af_min=0.1&af_max=0.5&limit=5")
check "GET /variants/22?af_min=0.1&af_max=0.5&limit=5" "200" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/af/population/22/16058766")
check "GET /af/population/22/16058766" "200" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/16058766")
check "GET /af/phenotype/22/16058766 (default)" "200" "$CODE"

# --- Custom Phenotype Criteria Tests ---
echo ""
echo "--- Custom Phenotype Criteria ---"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/16058766?hba1c_min=8.6")
check "GET /af/phenotype (HbA1c >= 8.6)" "200" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/16058766?diabetes=true&bmi_min=30")
check "GET /af/phenotype (diabetes + BMI >= 30)" "200" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/16058766?age_min=60")
check "GET /af/phenotype (age >= 60)" "200" "$CODE"

# --- Input Validation / Security Tests ---
# Use unique positions to avoid cache hits from earlier tests
echo ""
echo "--- Security Tests ---"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/variants/99/12345")
check "Invalid chrom → 400" "400" "$CODE"

CODE=$(curl -s -o /dev/null -w '%{http_code}' -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/17000001?diabetes=DROP")
check "Invalid diabetes param → 400" "400" "$CODE"

# --- Response Spot-Check ---
echo ""
echo "--- Response Spot-Check ---"

BODY=$(curl -s -H "x-api-key: $API_KEY" "$BASE/af/phenotype/22/17000002?hba1c_min=8.6")
echo "  HbA1c>=8.6 response:"
echo "  $BODY" | python3 -c "import sys,json; d=json.load(sys.stdin); [print(f'    {g[\"cohort\"]}: n={g[\"n_samples\"]}, af={float(g[\"af\"]):.4f}') for g in d.get('groups',[])]" 2>/dev/null || echo "  $BODY" | head -c 200

# --- Cache Performance Test ---
echo ""
echo "--- Cache Test ---"

START=$(date +%s%N)
curl -s -o /dev/null -H "x-api-key: $API_KEY" "$BASE/variants/22/16058766"
END=$(date +%s%N)
COLD_MS=$(( (END - START) / 1000000 ))
echo "  Cold call: ${COLD_MS}ms"

START=$(date +%s%N)
curl -s -o /dev/null -H "x-api-key: $API_KEY" "$BASE/variants/22/16058766"
END=$(date +%s%N)
HOT_MS=$(( (END - START) / 1000000 ))
echo "  Warm call: ${HOT_MS}ms"

if [ "$HOT_MS" -lt "$COLD_MS" ]; then
  echo "  Cache effect: ${COLD_MS}ms → ${HOT_MS}ms ($(( COLD_MS - HOT_MS ))ms faster)"
else
  echo "  Note: Cache may still be provisioning (~5 min after enable)"
fi

# --- Summary ---
echo ""
echo "============================================"
echo " Results: $PASS passed, $FAIL failed"
echo "============================================"

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
