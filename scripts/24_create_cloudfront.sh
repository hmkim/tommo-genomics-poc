#!/bin/bash
# scripts/24_create_cloudfront.sh
# Create CloudFront distribution in front of API Gateway
# - Cache key: path + all query strings (correct phenotype param caching)
# - Forwards x-api-key header to origin (API Gateway auth)
# - TTL: 3600s default (static 1000 Genomes data)
#
# Usage: bash scripts/24_create_cloudfront.sh

set -euo pipefail

REGION=ap-northeast-1
API_ID=1o1k4f1gv2
STAGE=v1
API_DOMAIN="${API_ID}.execute-api.${REGION}.amazonaws.com"
ORIGIN_ID="tommo-poc-api"

echo "============================================"
echo " Creating CloudFront Distribution"
echo " Origin: ${API_DOMAIN}/${STAGE}"
echo "============================================"

# --- Step 1: Create Cache Policy ---
echo ""
echo "--- Step 1: Create cache policy (path + query strings) ---"

CACHE_POLICY_ID=$(aws cloudfront create-cache-policy \
  --cache-policy-config '{
    "Name": "tommo-poc-cache-policy",
    "Comment": "Cache by path + all query strings, TTL 3600s",
    "DefaultTTL": 3600,
    "MaxTTL": 86400,
    "MinTTL": 0,
    "ParametersInCacheKeyAndForwardedToOrigin": {
      "EnableAcceptEncodingGzip": true,
      "EnableAcceptEncodingBrotli": true,
      "HeadersConfig": {
        "HeaderBehavior": "none"
      },
      "CookiesConfig": {
        "CookieBehavior": "none"
      },
      "QueryStringsConfig": {
        "QueryStringBehavior": "all"
      }
    }
  }' \
  --query 'CachePolicy.Id' --output text)
echo "  Cache Policy ID: $CACHE_POLICY_ID"

# --- Step 2: Create Origin Request Policy ---
echo ""
echo "--- Step 2: Create origin request policy (forward x-api-key) ---"

ORIGIN_POLICY_ID=$(aws cloudfront create-origin-request-policy \
  --origin-request-policy-config '{
    "Name": "tommo-poc-origin-policy",
    "Comment": "Forward x-api-key header to API Gateway",
    "HeadersConfig": {
      "HeaderBehavior": "whitelist",
      "Headers": {
        "Quantity": 1,
        "Items": ["x-api-key"]
      }
    },
    "CookiesConfig": {
      "CookieBehavior": "none"
    },
    "QueryStringsConfig": {
      "QueryStringBehavior": "all"
    }
  }' \
  --query 'OriginRequestPolicy.Id' --output text)
echo "  Origin Request Policy ID: $ORIGIN_POLICY_ID"

# --- Step 3: Create Distribution ---
echo ""
echo "--- Step 3: Create CloudFront distribution ---"

DIST_CONFIG=$(cat <<EOF
{
  "CallerReference": "tommo-poc-$(date +%s)",
  "Comment": "ToMMO PoC API - CloudFront cache for API Gateway",
  "Enabled": true,
  "Origins": {
    "Quantity": 1,
    "Items": [
      {
        "Id": "${ORIGIN_ID}",
        "DomainName": "${API_DOMAIN}",
        "OriginPath": "/${STAGE}",
        "CustomOriginConfig": {
          "HTTPPort": 80,
          "HTTPSPort": 443,
          "OriginProtocolPolicy": "https-only",
          "OriginSslProtocols": {
            "Quantity": 1,
            "Items": ["TLSv1.2"]
          }
        },
        "CustomHeaders": {
          "Quantity": 0
        },
        "OriginShield": {
          "Enabled": false
        }
      }
    ]
  },
  "DefaultCacheBehavior": {
    "TargetOriginId": "${ORIGIN_ID}",
    "ViewerProtocolPolicy": "https-only",
    "AllowedMethods": {
      "Quantity": 3,
      "Items": ["GET", "HEAD", "OPTIONS"],
      "CachedMethods": {
        "Quantity": 2,
        "Items": ["GET", "HEAD"]
      }
    },
    "CachePolicyId": "${CACHE_POLICY_ID}",
    "OriginRequestPolicyId": "${ORIGIN_POLICY_ID}",
    "Compress": true
  },
  "PriceClass": "PriceClass_200",
  "HttpVersion": "http2and3",
  "IsIPV6Enabled": true,
  "ViewerCertificate": {
    "CloudFrontDefaultCertificate": true
  },
  "Restrictions": {
    "GeoRestriction": {
      "RestrictionType": "none",
      "Quantity": 0
    }
  }
}
EOF
)

DIST_RESULT=$(aws cloudfront create-distribution \
  --distribution-config "$DIST_CONFIG" \
  --query 'Distribution.{Id:Id,Domain:DomainName,Status:Status}' \
  --output json)

DIST_ID=$(echo "$DIST_RESULT" | python3 -c "import sys,json; print(json.load(sys.stdin)['Id'])")
DIST_DOMAIN=$(echo "$DIST_RESULT" | python3 -c "import sys,json; print(json.load(sys.stdin)['Domain'])")
DIST_STATUS=$(echo "$DIST_RESULT" | python3 -c "import sys,json; print(json.load(sys.stdin)['Status'])")

echo "  Distribution ID: $DIST_ID"
echo "  Domain: $DIST_DOMAIN"
echo "  Status: $DIST_STATUS"

# --- Step 4: Save config ---
echo ""
echo "--- Step 4: Save configuration ---"

cat > /tmp/tommo-cloudfront.json <<JSONEOF
{
  "distribution_id": "$DIST_ID",
  "domain": "$DIST_DOMAIN",
  "cache_policy_id": "$CACHE_POLICY_ID",
  "origin_request_policy_id": "$ORIGIN_POLICY_ID",
  "origin": "${API_DOMAIN}/${STAGE}"
}
JSONEOF
echo "  Saved to /tmp/tommo-cloudfront.json"

# --- Summary ---
echo ""
echo "============================================"
echo " DONE"
echo "============================================"
echo ""
echo "CloudFront Domain: https://${DIST_DOMAIN}"
echo "Origin:            https://${API_DOMAIN}/${STAGE}"
echo ""
echo "Cache config:"
echo "  - Cache key: path + all query strings"
echo "  - Forward: x-api-key header (not in cache key)"
echo "  - Default TTL: 3600s (1 hour)"
echo "  - Max TTL: 86400s (24 hours)"
echo "  - Compression: gzip + brotli"
echo ""
echo "Note: Distribution takes 5-10 minutes to deploy."
echo "  Check status: aws cloudfront get-distribution --id $DIST_ID --query 'Distribution.Status'"
echo ""
echo "Test (after deployed):"
echo "  curl -H 'x-api-key: \$(cat /tmp/tommo-api-key.txt)' https://${DIST_DOMAIN}/health"
echo "  curl -H 'x-api-key: \$(cat /tmp/tommo-api-key.txt)' https://${DIST_DOMAIN}/variants/22/16058766"
