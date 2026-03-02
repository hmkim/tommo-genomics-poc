#!/usr/bin/env bash
# Test all ToMMO genomics API endpoints via API Gateway.
set -euo pipefail

REGION="ap-northeast-1"
API_NAME="tommo-poc-api"
STAGE="v1"

# Discover API ID
API_ID=$(aws apigateway get-rest-apis --region "${REGION}" \
    --query "items[?name=='${API_NAME}'].id" --output text)

if [ -z "${API_ID}" ] || [ "${API_ID}" = "None" ]; then
    echo "ERROR: API '${API_NAME}' not found. Run 22_create_api_gateway.sh first."
    exit 1
fi

BASE="https://${API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}"
echo "Testing API: ${BASE}"
echo ""

PASS=0
FAIL=0

test_endpoint() {
    local desc="$1"
    local url="$2"

    echo "--- ${desc} ---"
    echo "GET ${url}"
    RESPONSE=$(curl -s -w "\n%{http_code}" "${url}")
    HTTP_CODE=$(echo "${RESPONSE}" | tail -1)
    BODY=$(echo "${RESPONSE}" | sed '$d')

    if [ "${HTTP_CODE}" = "200" ]; then
        echo "Status: ${HTTP_CODE} OK"
        echo "${BODY}" | python3 -m json.tool 2>/dev/null || echo "${BODY}"
        PASS=$((PASS + 1))
    else
        echo "Status: ${HTTP_CODE} FAIL"
        echo "${BODY}" | python3 -m json.tool 2>/dev/null || echo "${BODY}"
        FAIL=$((FAIL + 1))
    fi
    echo ""
}

# 1. Health check
test_endpoint "Health Check" "${BASE}/health"

# 2. Single variant lookup
test_endpoint "Variant Lookup (chr22:16058766)" "${BASE}/variants/22/16058766"

# 3. Variant search by AF range
test_endpoint "Variant Search (chr22, AF 0.01-0.02, limit 5)" "${BASE}/variants/22?af_min=0.01&af_max=0.02&limit=5"

# 4. Population-stratified AF
test_endpoint "Population AF (chr22:16058766)" "${BASE}/af/population/22/16058766"

# 5. Diabetes vs Control AF
test_endpoint "Phenotype AF (chr22:16058766)" "${BASE}/af/phenotype/22/16058766"

echo "=== Results: ${PASS} passed, ${FAIL} failed ==="
if [ "${FAIL}" -gt 0 ]; then
    exit 1
fi
