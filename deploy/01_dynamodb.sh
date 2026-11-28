#!/usr/bin/env bash
# Creates the 4 DynamoDB tables (on-demand billing) + TTL on UserSessions. Safe to re-run.
set -euo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"

make_table () {   # name, then create-table args
  local name="$1"; shift
  if aws dynamodb describe-table --table-name "$name" >/dev/null 2>&1; then
    echo "exists:  $name"
  else
    aws dynamodb create-table --table-name "$name" --billing-mode PAY_PER_REQUEST "$@" >/dev/null
    aws dynamodb wait table-exists --table-name "$name"
    echo "created: $name"
  fi
}

make_table WebSocketUsers \
  --attribute-definitions AttributeName=user_id,AttributeType=S \
  --key-schema AttributeName=user_id,KeyType=HASH

make_table ChatSessions \
  --attribute-definitions AttributeName=chat_id,AttributeType=S \
  --key-schema AttributeName=chat_id,KeyType=HASH

make_table ChatMessages \
  --attribute-definitions AttributeName=chat_id,AttributeType=S AttributeName=timestamp,AttributeType=S \
  --key-schema AttributeName=chat_id,KeyType=HASH AttributeName=timestamp,KeyType=RANGE

make_table UserSessions \
  --attribute-definitions AttributeName=session_id,AttributeType=S \
  --key-schema AttributeName=session_id,KeyType=HASH

aws dynamodb update-time-to-live --table-name UserSessions \
  --time-to-live-specification "Enabled=true,AttributeName=ttl" >/dev/null 2>&1 || true
echo "TTL enabled on UserSessions (attribute: ttl)"
