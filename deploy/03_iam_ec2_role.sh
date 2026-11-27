#!/usr/bin/env bash
# Creates the EC2 instance role + profile: app permissions (DynamoDB/S3) + SSM Session Manager (no SSH needed).
# Usage: S3_BUCKET_NAME=<bucket> ./04_iam_ec2_role.sh
set -euo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
: "${S3_BUCKET_NAME:?Set S3_BUCKET_NAME}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ROLE=chat-app-ec2-role
HERE="$(cd "$(dirname "$0")" && pwd)"

aws iam create-role --role-name "$ROLE" --assume-role-policy-document "file://$HERE/ec2-trust-policy.json" >/dev/null 2>&1 || echo "role exists"

sed -e "s/__REGION__/${AWS_DEFAULT_REGION}/g" -e "s/__ACCOUNT_ID__/${ACCOUNT_ID}/g" -e "s/__BUCKET__/${S3_BUCKET_NAME}/g" \
  "$HERE/app-policy.json" > /tmp/app-policy.json
aws iam put-role-policy --role-name "$ROLE" --policy-name chat-app-access --policy-document file:///tmp/app-policy.json
aws iam attach-role-policy --role-name "$ROLE" --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore

aws iam create-instance-profile --instance-profile-name "$ROLE" >/dev/null 2>&1 || echo "profile exists"
aws iam add-role-to-instance-profile --instance-profile-name "$ROLE" --role-name "$ROLE" >/dev/null 2>&1 || true
echo "Instance profile ready: $ROLE"
