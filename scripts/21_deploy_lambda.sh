#!/usr/bin/env bash
# Deploy the ToMMO genomics Lambda function.
set -euo pipefail

REGION="ap-northeast-1"
ACCOUNT_ID="664263524008"
FUNCTION_NAME="tommo-poc-genomics-api"
ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/tommo-poc-lambda-role"
RUNTIME="python3.11"
HANDLER="lambda_function.lambda_handler"
TIMEOUT=30
MEMORY=256
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "=== Deploying Lambda: ${FUNCTION_NAME} ==="

# Package code
echo "Packaging api/ code..."
cd "${PROJECT_DIR}/api"
rm -f /tmp/lambda.zip
zip -r /tmp/lambda.zip *.py
echo "Package size: $(du -h /tmp/lambda.zip | cut -f1)"

# Create or update
if aws lambda get-function --function-name "${FUNCTION_NAME}" --region "${REGION}" >/dev/null 2>&1; then
    echo "Updating existing function..."
    aws lambda update-function-code \
        --function-name "${FUNCTION_NAME}" \
        --zip-file fileb:///tmp/lambda.zip \
        --region "${REGION}" \
        --output text --query 'FunctionArn'

    # Wait for update to complete
    echo "Waiting for function update..."
    aws lambda wait function-updated \
        --function-name "${FUNCTION_NAME}" \
        --region "${REGION}"

    # Update configuration
    aws lambda update-function-configuration \
        --function-name "${FUNCTION_NAME}" \
        --timeout "${TIMEOUT}" \
        --memory-size "${MEMORY}" \
        --region "${REGION}" \
        --output text --query 'FunctionArn' || true
else
    echo "Creating new function..."
    aws lambda create-function \
        --function-name "${FUNCTION_NAME}" \
        --runtime "${RUNTIME}" \
        --role "${ROLE_ARN}" \
        --handler "${HANDLER}" \
        --zip-file fileb:///tmp/lambda.zip \
        --timeout "${TIMEOUT}" \
        --memory-size "${MEMORY}" \
        --tags Project=tommo-poc \
        --region "${REGION}" \
        --output text --query 'FunctionArn'

    echo "Waiting for function to become active..."
    aws lambda wait function-active \
        --function-name "${FUNCTION_NAME}" \
        --region "${REGION}"
fi

LAMBDA_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${FUNCTION_NAME}"
echo ""
echo "Lambda ARN: ${LAMBDA_ARN}"

# Test invoke with health check
echo ""
echo "=== Testing health endpoint ==="
TEST_EVENT='{"path":"/health","httpMethod":"GET","queryStringParameters":null}'
aws lambda invoke \
    --function-name "${FUNCTION_NAME}" \
    --cli-binary-format raw-in-base64-out \
    --payload "${TEST_EVENT}" \
    --region "${REGION}" \
    /tmp/lambda_response.json \
    --output text --query 'StatusCode'

echo "Response:"
python3 -m json.tool /tmp/lambda_response.json

# Test variant lookup
echo ""
echo "=== Testing variant lookup: chr22:16058766 ==="
TEST_EVENT='{"path":"/variants/22/16058766","httpMethod":"GET","queryStringParameters":null}'
aws lambda invoke \
    --function-name "${FUNCTION_NAME}" \
    --cli-binary-format raw-in-base64-out \
    --payload "${TEST_EVENT}" \
    --region "${REGION}" \
    /tmp/lambda_response.json \
    --output text --query 'StatusCode'

echo "Response:"
python3 -m json.tool /tmp/lambda_response.json

echo ""
echo "=== Deploy complete ==="
