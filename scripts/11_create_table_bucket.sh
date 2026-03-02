#!/usr/bin/env bash
set -euo pipefail

REGION="ap-northeast-1"
BUCKET_NAME="tommo-poc-iceberg"
NAMESPACE="genomics"

echo "=== Layer 2: Create S3 Table Bucket ==="

# Create S3 Table Bucket
echo "Creating table bucket: ${BUCKET_NAME}..."
TABLE_BUCKET_ARN=$(aws s3tables create-table-bucket \
    --name "${BUCKET_NAME}" \
    --region "${REGION}" \
    --query 'arn' --output text 2>&1) || {
    # If bucket already exists, look it up
    echo "Create failed (may already exist), looking up ARN..."
    TABLE_BUCKET_ARN=$(aws s3tables list-table-buckets \
        --region "${REGION}" \
        --query "tableBuckets[?name=='${BUCKET_NAME}'].arn | [0]" \
        --output text)
}

echo "Table Bucket ARN: ${TABLE_BUCKET_ARN}"

# Create namespace
echo ""
echo "Creating namespace: ${NAMESPACE}..."
aws s3tables create-namespace \
    --table-bucket-arn "${TABLE_BUCKET_ARN}" \
    --namespace "${NAMESPACE}" \
    --region "${REGION}" 2>&1 || echo "(namespace may already exist)"

echo ""
echo "=== Verifying ==="
echo "Namespaces:"
aws s3tables list-namespaces \
    --table-bucket-arn "${TABLE_BUCKET_ARN}" \
    --region "${REGION}"

echo ""
echo "=== Table bucket + namespace ready ==="
echo ""
echo "IMPORTANT: Enable 'Integration with AWS analytics services' in the S3 console"
echo "for this table bucket to allow Athena queries."
echo "  Console: https://${REGION}.console.aws.amazon.com/s3/tablebuckets"
