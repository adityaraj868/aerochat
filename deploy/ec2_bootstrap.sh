#!/bin/bash
# EC2 user-data: installs Docker, Compose plugin and git on Amazon Linux 2023.
set -euxo pipefail
dnf install -y docker git
systemctl enable --now docker
usermod -aG docker ec2-user || true

ARCH=$(uname -m)   # x86_64 or aarch64
mkdir -p /usr/local/lib/docker/cli-plugins
curl -fsSL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-${ARCH}" \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
echo "bootstrap done" > /var/log/chat-bootstrap.done
