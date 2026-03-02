#!/usr/bin/env bash
# Create IAM role and inline policy for the ToMMO genomics Lambda function.
set -euo pipefail

REGION="ap-northeast-1"
ACCOUNT_ID="664263524008"
ROLE_NAME="tommo-poc-lambda-role"
POLICY_NAME="tommo-poc-lambda-policy"

echo "=== Creating Lambda execution role: ${ROLE_NAME} ==="

# Trust policy for Lambda
TRUST_POLICY='{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "lambda.amazonaws.com"},
    "Action": "sts:AssumeRole"
  }]
}'

# Create role (ignore if exists)
if aws iam get-role --role-name "${ROLE_NAME}" --region "${REGION}" >/dev/null 2>&1; then
    echo "Role ${ROLE_NAME} already exists, updating trust policy..."
    aws iam update-assume-role-policy \
        --role-name "${ROLE_NAME}" \
        --policy-document "${TRUST_POLICY}"
else
    echo "Creating role ${ROLE_NAME}..."
    aws iam create-role \
        --role-name "${ROLE_NAME}" \
        --assume-role-policy-document "${TRUST_POLICY}" \
        --tags Key=Project,Value=tommo-poc \
        --region "${REGION}"
fi

ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}"
echo "Role ARN: ${ROLE_ARN}"

# Inline policy: Athena, Glue, S3, CloudWatch Logs, Lake Formation
POLICY_DOC='{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AthenaExecution",
      "Effect": "Allow",
      "Action": [
        "athena:StartQueryExecution",
        "athena:StopQueryExecution",
        "athena:GetQueryExecution",
        "athena:GetQueryResults"
      ],
      "Resource": "arn:aws:athena:'"${REGION}"':'"${ACCOUNT_ID}"':workgroup/tommo-poc"
    },
    {
      "Sid": "GlueCatalogRead",
      "Effect": "Allow",
      "Action": [
        "glue:GetDatabase",
        "glue:GetDatabases",
        "glue:GetTable",
        "glue:GetTables",
        "glue:GetPartitions"
      ],
      "Resource": [
        "arn:aws:glue:'"${REGION}"':'"${ACCOUNT_ID}"':catalog",
        "arn:aws:glue:'"${REGION}"':'"${ACCOUNT_ID}"':catalog/s3tablescatalog",
        "arn:aws:glue:'"${REGION}"':'"${ACCOUNT_ID}"':catalog/s3tablescatalog/tommo-poc-iceberg",
        "arn:aws:glue:'"${REGION}"':'"${ACCOUNT_ID}"':database/s3tablescatalog/tommo-poc-iceberg/genomics",
        "arn:aws:glue:'"${REGION}"':'"${ACCOUNT_ID}"':table/s3tablescatalog/tommo-poc-iceberg/genomics/*"
      ]
    },
    {
      "Sid": "S3ResultsReadWrite",
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:PutObject",
        "s3:GetBucketLocation",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::tommo-poc-nrt",
        "arn:aws:s3:::tommo-poc-nrt/athena-results/*"
      ]
    },
    {
      "Sid": "LakeFormationAccess",
      "Effect": "Allow",
      "Action": [
        "lakeformation:GetDataAccess"
      ],
      "Resource": "*"
    },
    {
      "Sid": "CloudWatchLogs",
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:'"${REGION}"':'"${ACCOUNT_ID}"':log-group:/aws/lambda/tommo-poc-genomics-api:*"
    }
  ]
}'

echo "Putting inline policy: ${POLICY_NAME}..."
aws iam put-role-policy \
    --role-name "${ROLE_NAME}" \
    --policy-name "${POLICY_NAME}" \
    --policy-document "${POLICY_DOC}"

# Grant Lake Formation permissions for S3 Tables catalog
CATALOG_ID="${ACCOUNT_ID}:s3tablescatalog/tommo-poc-iceberg"
echo "Granting Lake Formation database permission..."
aws lakeformation grant-permissions \
    --principal DataLakePrincipalIdentifier="${ROLE_ARN}" \
    --resource "{\"Database\":{\"CatalogId\":\"${CATALOG_ID}\",\"Name\":\"genomics\"}}" \
    --permissions DESCRIBE \
    --region "${REGION}" 2>/dev/null || echo "  (already granted)"

echo "Granting Lake Formation table permission..."
aws lakeformation grant-permissions \
    --principal DataLakePrincipalIdentifier="${ROLE_ARN}" \
    --resource "{\"Table\":{\"CatalogId\":\"${CATALOG_ID}\",\"DatabaseName\":\"genomics\",\"TableWildcard\":{}}}" \
    --permissions SELECT DESCRIBE \
    --region "${REGION}" 2>/dev/null || echo "  (already granted)"

echo ""
echo "=== Done ==="
echo "Role ARN: ${ROLE_ARN}"
echo "Wait ~10s for IAM propagation before creating Lambda."
