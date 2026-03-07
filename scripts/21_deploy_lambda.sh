#!/bin/bash
# scripts/21_deploy_lambda.sh
# Package and deploy Lambda function code
#
# Usage: bash scripts/21_deploy_lambda.sh

set -euo pipefail

REGION=ap-northeast-1
FUNCTION_NAME=tommo-poc-genomics-api
API_DIR="$(cd "$(dirname "$0")/../api" && pwd)"
ZIP_FILE="/tmp/tommo-lambda.zip"

echo "=== Deploying $FUNCTION_NAME ==="

# Package
echo "Packaging from $API_DIR ..."
cd "$API_DIR"
rm -f "$ZIP_FILE"
zip -j "$ZIP_FILE" lambda_function.py athena_client.py queries.py
echo "  Created $ZIP_FILE ($(du -h "$ZIP_FILE" | cut -f1))"

# Deploy
echo "Updating function code ..."
aws lambda update-function-code \
  --function-name "$FUNCTION_NAME" \
  --zip-file "fileb://$ZIP_FILE" \
  --region "$REGION" \
  --query '{FunctionName:FunctionName,LastModified:LastModified,CodeSize:CodeSize}' \
  --output table

echo ""
echo "=== Deploy complete ==="
