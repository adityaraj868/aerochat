#!/usr/bin/env bash
# Creates the Cognito User Pool, hosted-UI domain and app client (with secret).
# Usage: APP_BASE_URL=https://dxxxx.cloudfront.net COGNITO_DOMAIN_PREFIX=mychat-abc123 ./03_cognito.sh
# COGNITO_DOMAIN_PREFIX must be globally unique, lowercase letters/digits/hyphens, and must not contain "aws" or "cognito".
set -euo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
: "${APP_BASE_URL:?Set APP_BASE_URL to your CloudFront https URL}"
: "${COGNITO_DOMAIN_PREFIX:?Set a unique COGNITO_DOMAIN_PREFIX}"

POOL_ID=$(aws cognito-idp create-user-pool \
  --pool-name chat-app-users \
  --username-attributes email \
  --auto-verified-attributes email \
  --query 'UserPool.Id' --output text)

aws cognito-idp create-user-pool-domain --domain "$COGNITO_DOMAIN_PREFIX" --user-pool-id "$POOL_ID" >/dev/null

CLIENT_JSON=$(aws cognito-idp create-user-pool-client \
  --user-pool-id "$POOL_ID" \
  --client-name chat-app-web \
  --generate-secret \
  --allowed-o-auth-flows code \
  --allowed-o-auth-flows-user-pool-client \
  --allowed-o-auth-scopes openid email phone \
  --callback-urls "${APP_BASE_URL}/authorize" \
  --logout-urls "${APP_BASE_URL}/login" \
  --supported-identity-providers COGNITO \
  --explicit-auth-flows ALLOW_REFRESH_TOKEN_AUTH \
  --query 'UserPoolClient.{id:ClientId,secret:ClientSecret}' --output json)

CLIENT_ID=$(echo "$CLIENT_JSON" | python3 -c "import sys,json;print(json.load(sys.stdin)['id'])")
CLIENT_SECRET=$(echo "$CLIENT_JSON" | python3 -c "import sys,json;print(json.load(sys.stdin)['secret'])")

echo
echo "Put these in .env on the server:"
echo "COGNITO_USER_POOL_ID=$POOL_ID"
echo "COGNITO_APP_CLIENT_ID=$CLIENT_ID"
echo "COGNITO_APP_CLIENT_SECRET=$CLIENT_SECRET"
echo "COGNITO_DOMAIN=https://${COGNITO_DOMAIN_PREFIX}.auth.${AWS_DEFAULT_REGION}.amazoncognito.com"
