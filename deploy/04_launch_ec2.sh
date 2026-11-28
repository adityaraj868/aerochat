#!/usr/bin/env bash
# Launches the EC2 instance (Amazon Linux 2023) in the default VPC.
# - Port 80 open ONLY to CloudFront (managed prefix list); no SSH port (use SSM Session Manager).
# - IMDS hop limit 2 so the app *inside Docker* can use the instance role credentials.
# Usage: ./05_launch_ec2.sh            (INSTANCE_TYPE defaults to t3.small - free-tier eligible on new accounts)
set -euo pipefail
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
INSTANCE_TYPE="${INSTANCE_TYPE:-t3.small}"
HERE="$(cd "$(dirname "$0")" && pwd)"

VPC_ID=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)

SG_ID=$(aws ec2 describe-security-groups --filters Name=group-name,Values=chat-app-sg Name=vpc-id,Values="$VPC_ID" \
        --query 'SecurityGroups[0].GroupId' --output text)
if [ "$SG_ID" = "None" ]; then
  SG_ID=$(aws ec2 create-security-group --group-name chat-app-sg --description "chat app - HTTP from CloudFront only" \
          --vpc-id "$VPC_ID" --query GroupId --output text)
  PL_ID=$(aws ec2 describe-managed-prefix-lists \
          --filters Name=prefix-list-name,Values=com.amazonaws.global.cloudfront.origin-facing \
          --query 'PrefixLists[0].PrefixListId' --output text)
  aws ec2 authorize-security-group-ingress --group-id "$SG_ID" \
    --ip-permissions "IpProtocol=tcp,FromPort=80,ToPort=80,PrefixListIds=[{PrefixListId=$PL_ID}]" >/dev/null
fi

AMI_ID=$(aws ssm get-parameter \
  --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query Parameter.Value --output text)

INSTANCE_ID=$(aws ec2 run-instances \
  --image-id "$AMI_ID" --instance-type "$INSTANCE_TYPE" \
  --iam-instance-profile Name=chat-app-ec2-role \
  --security-group-ids "$SG_ID" \
  --metadata-options "HttpTokens=required,HttpPutResponseHopLimit=2,HttpEndpoint=enabled" \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=20,VolumeType=gp3}' \
  --user-data "file://$HERE/ec2_bootstrap.sh" \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=chat-app}]' \
  --query 'Instances[0].InstanceId' --output text)

aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
DNS=$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].PublicDnsName' --output text)
echo
echo "INSTANCE_ID=$INSTANCE_ID"
echo "ORIGIN_DOMAIN (use as CloudFront origin) = $DNS"
