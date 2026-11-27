#!/usr/bin/env bash
# Run ON the EC2 instance, inside the repo folder, to roll out new code.
set -euo pipefail
git pull
sudo docker compose up -d --build
sudo docker image prune -f
