#!/bin/bash
# scripts/22_create_api_gateway.sh
# Adds API Key authentication + stage caching to existing tommo-poc-api
#
# Prerequisites: API Gateway 1o1k4f1gv2 with {proxy+} and stage v1 already exist
# Run: bash scripts/22_create_api_gateway.sh

set -euo pipefail

REGION=ap-northeast-1
API_ID=1o1k4f1gv2
ROOT_ID=ptyyetcbae
PROXY_ID=ybk0h1
LAMBDA_ARN="arn:aws:lambda:ap-northeast-1:664263524008:function:tommo-poc-genomics-api"
LAMBDA_URI="arn:aws:apigateway:${REGION}:lambda:path/2015-03-31/functions/${LAMBDA_ARN}/invocations"
STAGE=v1
ACCOUNT_ID=664263524008

echo "============================================"
echo " Adding API Key Auth + Caching"
echo " API: tommo-poc-api ($API_ID)"
echo "============================================"

# --- Step 1: Create /health resource with unauthenticated GET ---
echo ""
echo "--- Step 1: Create /health resource (no API key required) ---"

HEALTH_ID=$(aws apigateway create-resource \
  --rest-api-id "$API_ID" \
  --parent-id "$ROOT_ID" \
  --path-part "health" \
  --region "$REGION" \
  --query 'id' --output text)
echo "  /health resource ID: $HEALTH_ID"

aws apigateway put-method \
  --rest-api-id "$API_ID" \
  --resource-id "$HEALTH_ID" \
  --http-method GET \
  --authorization-type NONE \
  --no-api-key-required \
  --region "$REGION" > /dev/null
echo "  GET method added (apiKeyRequired=false)"

aws apigateway put-integration \
  --rest-api-id "$API_ID" \
  --resource-id "$HEALTH_ID" \
  --http-method GET \
  --type AWS_PROXY \
  --integration-http-method POST \
  --uri "$LAMBDA_URI" \
  --region "$REGION" > /dev/null
echo "  Lambda proxy integration added"

# Add Lambda permission for /health
aws lambda add-permission \
  --function-name tommo-poc-genomics-api \
  --statement-id apigateway-health \
  --action lambda:InvokeFunction \
  --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:${REGION}:${ACCOUNT_ID}:${API_ID}/*/GET/health" \
  --region "$REGION" > /dev/null
echo "  Lambda invoke permission added"

# --- Step 2: Set apiKeyRequired=true on {proxy+} ANY ---
echo ""
echo "--- Step 2: Require API key on {proxy+} ANY ---"

aws apigateway update-method \
  --rest-api-id "$API_ID" \
  --resource-id "$PROXY_ID" \
  --http-method ANY \
  --patch-operations 'op=replace,path=/apiKeyRequired,value=true' \
  --region "$REGION" > /dev/null
echo "  {proxy+} ANY: apiKeyRequired=true"

# --- Step 3: Set apiKeyRequired=true on root ANY ---
echo ""
echo "--- Step 3: Require API key on root ANY ---"

aws apigateway update-method \
  --rest-api-id "$API_ID" \
  --resource-id "$ROOT_ID" \
  --http-method ANY \
  --patch-operations 'op=replace,path=/apiKeyRequired,value=true' \
  --region "$REGION" > /dev/null
echo "  / ANY: apiKeyRequired=true"

# --- Step 4: Create API key ---
echo ""
echo "--- Step 4: Create API key ---"

API_KEY_ID=$(aws apigateway create-api-key \
  --name "tommo-poc-key" \
  --enabled \
  --tags Project=tommo-poc \
  --region "$REGION" \
  --query 'id' --output text)
echo "  API Key ID: $API_KEY_ID"

API_KEY_VALUE=$(aws apigateway get-api-key \
  --api-key "$API_KEY_ID" \
  --include-value \
  --region "$REGION" \
  --query 'value' --output text)
echo "  API Key Value: ${API_KEY_VALUE:0:8}..."

# --- Step 5: Create usage plan ---
echo ""
echo "--- Step 5: Create usage plan (50 req/s, burst 100, 10K/day) ---"

PLAN_ID=$(aws apigateway create-usage-plan \
  --name "tommo-poc-plan" \
  --description "ToMMO PoC: 50 req/s, burst 100, 10K/day" \
  --throttle burstLimit=100,rateLimit=50 \
  --quota limit=10000,period=DAY \
  --api-stages "apiId=${API_ID},stage=${STAGE}" \
  --region "$REGION" \
  --query 'id' --output text)
echo "  Usage Plan ID: $PLAN_ID"

# --- Step 6: Associate API key with usage plan ---
echo ""
echo "--- Step 6: Associate API key with usage plan ---"

aws apigateway create-usage-plan-key \
  --usage-plan-id "$PLAN_ID" \
  --key-id "$API_KEY_ID" \
  --key-type API_KEY \
  --region "$REGION" > /dev/null
echo "  API key linked to usage plan"

# --- Step 7: Configure {proxy+} cache key to include path ---
echo ""
echo "--- Step 7: Configure cache key (proxy path parameter) ---"

aws apigateway update-method \
  --rest-api-id "$API_ID" \
  --resource-id "$PROXY_ID" \
  --http-method ANY \
  --patch-operations 'op=add,path=/requestParameters/method.request.path.proxy,value=true' \
  --region "$REGION" > /dev/null

aws apigateway update-integration \
  --rest-api-id "$API_ID" \
  --resource-id "$PROXY_ID" \
  --http-method ANY \
  --patch-operations 'op=add,path=/cacheKeyParameters/method.request.path.proxy' \
  --region "$REGION" > /dev/null
echo "  Cache key: method.request.path.proxy"

# --- Step 8: Deploy changes ---
echo ""
echo "--- Step 8: Create new deployment ---"

DEPLOY_ID=$(aws apigateway create-deployment \
  --rest-api-id "$API_ID" \
  --stage-name "$STAGE" \
  --description "Add API key auth + /health resource + cache key fix" \
  --region "$REGION" \
  --query 'id' --output text)
echo "  Deployment ID: $DEPLOY_ID"

# --- Step 9: Enable stage cache ---
echo ""
echo "--- Step 9: Enable API Gateway cache (0.5 GB, TTL 3600s) ---"

aws apigateway update-stage \
  --rest-api-id "$API_ID" \
  --stage-name "$STAGE" \
  --patch-operations \
    'op=replace,path=/cacheClusterEnabled,value=true' \
    'op=replace,path=/cacheClusterSize,value=0.5' \
  --region "$REGION" > /dev/null
echo "  Cache cluster: 0.5 GB (provisioning ~5 min)"

# Set method-level cache settings
aws apigateway update-stage \
  --rest-api-id "$API_ID" \
  --stage-name "$STAGE" \
  --patch-operations \
    'op=replace,path=/*/*/caching/enabled,value=true' \
    'op=replace,path=/*/*/caching/ttlInSeconds,value=3600' \
    'op=replace,path=/*/*/caching/dataEncrypted,value=true' \
  --region "$REGION" > /dev/null
echo "  Default TTL: 3600s, encryption: enabled"

# --- Step 10: Save API key ---
echo ""
echo "--- Step 10: Save API key ---"
echo "$API_KEY_VALUE" > /tmp/tommo-api-key.txt
echo "  Saved to /tmp/tommo-api-key.txt"

# --- Summary ---
echo ""
echo "============================================"
echo " DONE"
echo "============================================"
echo ""
echo "Base URL: https://${API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}"
echo "API Key:  $API_KEY_VALUE"
echo ""
echo "Test (no key — should work):"
echo "  curl https://${API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}/health"
echo ""
echo "Test (with key):"
echo "  curl -H 'x-api-key: ${API_KEY_VALUE}' https://${API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE}/variants/22/16058766"
echo ""
echo "Note: Cache cluster takes ~5 minutes to provision."
echo "      Run 'bash scripts/23_test_api.sh' after provisioning."
