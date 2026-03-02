#!/usr/bin/env bash
# Create API Gateway REST API with {proxy+} → Lambda proxy integration.
set -euo pipefail

REGION="ap-northeast-1"
ACCOUNT_ID="664263524008"
API_NAME="tommo-poc-api"
FUNCTION_NAME="tommo-poc-genomics-api"
STAGE_NAME="v1"
LAMBDA_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${FUNCTION_NAME}"

echo "=== Creating API Gateway: ${API_NAME} ==="

# Check if API already exists
EXISTING_API_ID=$(aws apigateway get-rest-apis --region "${REGION}" \
    --query "items[?name=='${API_NAME}'].id" --output text 2>/dev/null || true)

if [ -n "${EXISTING_API_ID}" ] && [ "${EXISTING_API_ID}" != "None" ]; then
    API_ID="${EXISTING_API_ID}"
    echo "API already exists: ${API_ID}"
else
    echo "Creating REST API..."
    API_ID=$(aws apigateway create-rest-api \
        --name "${API_NAME}" \
        --description "ToMMO PoC Genomics API" \
        --endpoint-configuration types=REGIONAL \
        --tags Project=tommo-poc \
        --region "${REGION}" \
        --query 'id' --output text)
    echo "Created API: ${API_ID}"
fi

# Get root resource ID
ROOT_ID=$(aws apigateway get-resources \
    --rest-api-id "${API_ID}" \
    --region "${REGION}" \
    --query 'items[?path==`/`].id' --output text)
echo "Root resource: ${ROOT_ID}"

# Create {proxy+} resource (if not exists)
PROXY_ID=$(aws apigateway get-resources \
    --rest-api-id "${API_ID}" \
    --region "${REGION}" \
    --query "items[?pathPart=='{proxy+}'].id" --output text 2>/dev/null || true)

if [ -z "${PROXY_ID}" ] || [ "${PROXY_ID}" = "None" ]; then
    echo "Creating {proxy+} resource..."
    PROXY_ID=$(aws apigateway create-resource \
        --rest-api-id "${API_ID}" \
        --parent-id "${ROOT_ID}" \
        --path-part '{proxy+}' \
        --region "${REGION}" \
        --query 'id' --output text)
    echo "Created proxy resource: ${PROXY_ID}"
else
    echo "Proxy resource exists: ${PROXY_ID}"
fi

# Put ANY method on {proxy+}
echo "Setting up ANY method on {proxy+}..."
aws apigateway put-method \
    --rest-api-id "${API_ID}" \
    --resource-id "${PROXY_ID}" \
    --http-method ANY \
    --authorization-type NONE \
    --region "${REGION}" 2>/dev/null || echo "  (method already exists)"

# Lambda proxy integration on {proxy+}
echo "Setting Lambda proxy integration on {proxy+}..."
INTEGRATION_URI="arn:aws:apigateway:${REGION}:lambda:path/2015-03-31/functions/${LAMBDA_ARN}/invocations"
aws apigateway put-integration \
    --rest-api-id "${API_ID}" \
    --resource-id "${PROXY_ID}" \
    --http-method ANY \
    --type AWS_PROXY \
    --integration-http-method POST \
    --uri "${INTEGRATION_URI}" \
    --region "${REGION}"

# Also handle root path (for /health)
echo "Setting up ANY method on root /..."
aws apigateway put-method \
    --rest-api-id "${API_ID}" \
    --resource-id "${ROOT_ID}" \
    --http-method ANY \
    --authorization-type NONE \
    --region "${REGION}" 2>/dev/null || echo "  (method already exists)"

echo "Setting Lambda proxy integration on root /..."
aws apigateway put-integration \
    --rest-api-id "${API_ID}" \
    --resource-id "${ROOT_ID}" \
    --http-method ANY \
    --type AWS_PROXY \
    --integration-http-method POST \
    --uri "${INTEGRATION_URI}" \
    --region "${REGION}"

# Grant API Gateway permission to invoke Lambda
echo "Adding Lambda invoke permission for API Gateway..."
aws lambda add-permission \
    --function-name "${FUNCTION_NAME}" \
    --statement-id "apigateway-invoke-${API_ID}" \
    --action lambda:InvokeFunction \
    --principal apigateway.amazonaws.com \
    --source-arn "arn:aws:execute-api:${REGION}:${ACCOUNT_ID}:${API_ID}/*" \
    --region "${REGION}" 2>/dev/null || echo "  (permission already exists)"

# Deploy to stage
echo "Deploying to stage: ${STAGE_NAME}..."
aws apigateway create-deployment \
    --rest-api-id "${API_ID}" \
    --stage-name "${STAGE_NAME}" \
    --description "Initial deployment" \
    --region "${REGION}" \
    --output text --query 'id'

API_URL="https://${API_ID}.execute-api.${REGION}.amazonaws.com/${STAGE_NAME}"
echo ""
echo "=== API Gateway deployed ==="
echo "API ID:  ${API_ID}"
echo "Stage:   ${STAGE_NAME}"
echo "Base URL: ${API_URL}"
echo ""
echo "Endpoints:"
echo "  GET ${API_URL}/health"
echo "  GET ${API_URL}/variants/{chrom}/{pos}"
echo "  GET ${API_URL}/variants/{chrom}?af_min=0&af_max=0.5&limit=10"
echo "  GET ${API_URL}/af/population/{chrom}/{pos}"
echo "  GET ${API_URL}/af/phenotype/{chrom}/{pos}"
