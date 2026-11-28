"""Generate a CloudFormation template that builds this checkout in CodeBuild."""

import base64
import gzip
import hashlib
import io
import json
from pathlib import Path
import tarfile


ROOT = Path(__file__).resolve().parent.parent
SOURCE_FILES = (
    "Dockerfile", "requirements.txt", "main.py", "config.py", "auth.py",
    "aws_services.py", "connection_manager.py", "handler_messages.py", "client.html",
)


def make_source_bundle():
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w") as archive:
        for name in SOURCE_FILES:
            data = (ROOT / name).read_bytes()
            entry = tarfile.TarInfo(name)
            entry.size = len(data)
            archive.addfile(entry, io.BytesIO(data))
    return gzip.compress(buffer.getvalue(), mtime=0)


def make_template(bundle):
    tag = hashlib.sha256(bundle).hexdigest()[:16]
    source_archive = base64.b64encode(bundle).decode("ascii")
    buildspec = {
        "version": "0.2",
        "phases": {
            "pre_build": {"commands": [
                'printf "%s" "' + source_archive + '" | base64 -d | tar xz',
                'aws ecr get-login-password | docker login --username AWS --password-stdin "${IMAGE_URI%%/*}"',
            ]},
            "build": {"commands": ['docker build -t "$IMAGE_URI" .']},
            "post_build": {"commands": ['test "$CODEBUILD_BUILD_SUCCEEDING" -eq 1', 'docker push "$IMAGE_URI"']},
        },
    }
    return {
        "AWSTemplateFormatVersion": "2010-09-09",
        "Description": "Aerochat build project and private image repository",
        "Resources": {
            "Repository": {
                "Type": "AWS::ECR::Repository",
                "Properties": {
                    "RepositoryName": "aerochat-demo",
                    "EmptyOnDelete": True,
                    "ImageTagMutability": "IMMUTABLE",
                },
            },
            "BuildLog": {
                "Type": "AWS::Logs::LogGroup",
                "Properties": {
                    "LogGroupName": "/aws/codebuild/aerochat-demo-image",
                    "RetentionInDays": 3,
                },
            },
            "BuildRole": {
                "Type": "AWS::IAM::Role",
                "Properties": {
                    "AssumeRolePolicyDocument": {
                        "Version": "2012-10-17",
                        "Statement": [{
                            "Effect": "Allow",
                            "Principal": {"Service": "codebuild.amazonaws.com"},
                            "Action": "sts:AssumeRole",
                            "Condition": {"StringEquals": {"aws:SourceAccount": {"Ref": "AWS::AccountId"}},
                                          "ArnEquals": {"aws:SourceArn": {"Fn::Sub": "arn:${AWS::Partition}:codebuild:${AWS::Region}:${AWS::AccountId}:project/aerochat-demo-image"}}},
                        }],
                    },
                    "Policies": [{
                        "PolicyName": "PushAerochatImage",
                        "PolicyDocument": {
                            "Version": "2012-10-17",
                            "Statement": [
                                {"Effect": "Allow", "Action": "ecr:GetAuthorizationToken", "Resource": "*"},
                                {"Effect": "Allow", "Action": [
                                    "ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer",
                                    "ecr:BatchGetImage", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
                                    "ecr:CompleteLayerUpload", "ecr:PutImage",
                                ], "Resource": {"Fn::GetAtt": ["Repository", "Arn"]}},
                                {"Effect": "Allow", "Action": ["logs:CreateLogStream", "logs:PutLogEvents"],
                                 "Resource": {"Fn::GetAtt": ["BuildLog", "Arn"]}},
                            ],
                        },
                    }],
                },
            },
            "BuildProject": {
                "Type": "AWS::CodeBuild::Project",
                "Properties": {
                    "Name": "aerochat-demo-image",
                    "ServiceRole": {"Fn::GetAtt": ["BuildRole", "Arn"]},
                    "TimeoutInMinutes": 15,
                    "Artifacts": {"Type": "NO_ARTIFACTS"},
                    "Source": {"Type": "NO_SOURCE", "BuildSpec": json.dumps(buildspec)},
                    "Environment": {
                        "Type": "LINUX_CONTAINER",
                        "ComputeType": "BUILD_GENERAL1_SMALL",
                        "Image": "aws/codebuild/standard:7.0",
                        "PrivilegedMode": True,
                        "EnvironmentVariables": [{
                            "Name": "IMAGE_URI",
                            "Value": {"Fn::Sub": "${Repository.RepositoryUri}:" + tag},
                        }],
                    },
                    "LogsConfig": {"CloudWatchLogs": {"Status": "ENABLED", "GroupName": {"Ref": "BuildLog"}}},
                },
            },
        },
        "Outputs": {"ImageUri": {"Value": {"Fn::Sub": "${Repository.RepositoryUri}:" + tag}}},
    }


if __name__ == "__main__":
    print(json.dumps(make_template(make_source_bundle()), indent=2))
