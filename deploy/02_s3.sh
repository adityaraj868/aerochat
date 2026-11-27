#!/usr/bin/env bash
# Creates the private S3 bucket for chat file uploads + CORS for browser PUT/GET.
# Run once now (bucket only), and AGAIN after CloudFront exists to set CORS:
#   ./02_s3.sh
#   APP_BASE_URL=https://dxxxx.cloudfront.net ./02_s3.sh
set -euo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
APP_BASE_URL="${APP_BASE_URL:-}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET="${S3_BUCKET_NAME:-chat-app-files-${ACCOUNT_ID}-${AWS_DEFAULT_REGION}}"

if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
  if [ "$AWS_DEFAULT_REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$BUCKET" >/dev/null
  else
    aws s3api create-bucket --bucket "$BUCKET" \
      --create-bucket-configuration LocationConstraint="$AWS_DEFAULT_REGION" >/dev/null
  fi
fi

aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

if [ -n "$APP_BASE_URL" ]; then
aws s3api put-bucket-cors --bucket "$BUCKET" --cors-configuration "{
  \"CORSRules\": [{
    \"AllowedOrigins\": [\"${APP_BASE_URL}\"],
    \"AllowedMethods\": [\"GET\", \"PUT\", \"HEAD\"],
    \"AllowedHeaders\": [\"*\"],
    \"ExposeHeaders\": [\"ETag\"],
    \"MaxAgeSeconds\": 3000
  }]
}"
  echo "CORS set for $APP_BASE_URL"
else
  echo "APP_BASE_URL not set -> CORS skipped (re-run after CloudFront is created)"
fi
echo
echo "S3_BUCKET_NAME=$BUCKET     <-- put this in .env"
