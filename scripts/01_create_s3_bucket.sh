#!/usr/bin/env bash
set -euo pipefail

BUCKET="tommo-poc-nrt"
REGION="ap-northeast-1"

echo "=== Creating S3 bucket: ${BUCKET} in ${REGION} ==="

# Create bucket
aws s3api create-bucket \
  --bucket "${BUCKET}" \
  --region "${REGION}" \
  --create-bucket-configuration LocationConstraint="${REGION}"

echo "Bucket created."

# Add tags
aws s3api put-bucket-tagging \
  --bucket "${BUCKET}" \
  --region "${REGION}" \
  --tagging 'TagSet=[{Key=Project,Value=tommo-poc},{Key=Layer,Value=raw-vcf}]'

echo "Tags applied."
echo "=== Done ==="
