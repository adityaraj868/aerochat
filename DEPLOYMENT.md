# 🚀 AeroChat AWS Deployment Guide

This guide documents how to deploy **AeroChat** to Amazon Web Services (AWS). It covers:
1. **Primary Production Deployment**: Direct EC2 Single-Host deployment in Mumbai (`ap-south-1`) with Nginx and Let's Encrypt TLS (matches the active live demo at `https://65.1.51.172/`).
2. **Alternative CloudFront + Docker Setup**: Script-driven deployment using CloudFront for HTTPS.
3. **Reference Multi-Container ECS Fargate Setup**: Architecture for horizontal auto-scaling with ALB and ElastiCache.
4. **Local Development Setup**: Running locally using `uv` or Docker Compose.
5. **Operational Runbook, Maintenance & Cleanup**.

---

## 📍 1. Primary Live Deployment: Direct EC2 with CloudFormation

This is the exact deployment method used for the active Mumbai demo at **[https://65.1.51.172/](https://65.1.51.172/)**. It runs the FastAPI application and Nginx on a single `t3.small` EC2 instance, connecting to managed DynamoDB, S3, and Cognito services.

### Architecture Highlights
* **Compute**: Single EC2 `t3.small` (Amazon Linux 2023) in Mumbai (`ap-south-1`).
* **Networking**: Elastic IP (retains static IP across stop/starts), ports 80 and 443 open.
* **TLS / SSL**: Let's Encrypt ACME shortlived IP certificate managed via Certbot and automated twice-daily systemd renewal timers.
* **Reverse Proxy**: Nginx with WebSocket upgrade handling (`map $http_upgrade $aerochat_connection`) proxying to Uvicorn on `127.0.0.1:8000`.
* **Security & IAM**: EC2 instance profile (`AerochatDirectHostRole`) granting least-privilege access to DynamoDB tables, S3 attachment bucket, and Cognito describe operations. No static AWS credentials reside on disk.

```
Browser --HTTPS (443) / WSS--> Nginx Reverse Proxy (Port 443, Let's Encrypt TLS)
                                  |--> Proxy Pass (HTTP 127.0.0.1:8000)
                                         FastAPI (Uvicorn systemd service)
                                            |--> Amazon DynamoDB (4 tables)
                                            |--> Amazon S3 (Presigned upload/download)
                                            |--> Redis (Standalone / Local)
Cognito Hosted UI <-- OAuth2 Code Exchange --+
```

---

### Step-by-Step Provisioning

#### Step 1: Deploy Application Services Stack
Create the DynamoDB tables, S3 attachment bucket, and Cognito User Pool:

1. Open AWS CloudFormation in Mumbai (`ap-south-1`).
2. Choose **Create stack (with new resources)** -> **Upload a template file**.
3. Select [deploy/application-services.json](deploy/application-services.json).
4. Name the stack: `aerochat-demo`.
5. Parameters:
   * `AppOrigin`: Initially leave as `http://localhost:8000` (we will update this once the public IP is assigned).
   * `CognitoDomainPrefix`: Enter a globally unique lowercase string (e.g., `aerochat-mumbai-2026`).
6. Click **Next** through default settings and click **Submit**.
7. Wait until the stack reaches `CREATE_COMPLETE` (~2 minutes).

#### Step 2: Deploy Host Infrastructure Stack
1. In CloudFormation, create a new stack using [deploy/aws-direct-ec2-host.json](deploy/aws-direct-ec2-host.json).
2. Name the stack: `aerochat-demo-host`.
3. Acknowledge IAM capabilities (`CAPABILITY_NAMED_IAM`) and click **Submit**.
4. The template will:
   * Allocate an Elastic IP.
   * Create the security group allowing TCP ports 80 and 443.
   * Create the IAM role `AerochatDirectHostRole` and instance profile.
   * Launch a `t3.small` instance running [deploy/ec2-host-bootstrap.sh](deploy/ec2-host-bootstrap.sh) via user data.
5. Wait for `CREATE_COMPLETE`. Note the output **PublicAddress** (e.g., `65.1.51.172`).

#### Step 3: Update Application Services Origin
Now that your Elastic IP is known:
1. Open CloudFormation and select the `aerochat-demo` stack.
2. Click **Update** -> **Use current template**.
3. Change `AppOrigin` to your HTTPS URL: `https://<YOUR_ELASTIC_IP>` (e.g. `https://65.1.51.172`, **no trailing slash**).
4. Submit the update. CloudFormation updates the S3 CORS configuration and Cognito callback URL in place.

#### Step 4: Verify Live Services
1. Open `https://<YOUR_ELASTIC_IP>/health` in your browser. Expected: `{"status":"ok"}`.
2. Open `https://<YOUR_ELASTIC_IP>/` -> You should be redirected to the Cognito Hosted UI login screen.
3. Sign up with an email address, verify via verification code, and start chatting!

---

### How Host Bootstrap Works ([deploy/ec2-host-bootstrap.sh](deploy/ec2-host-bootstrap.sh))

When the EC2 host boots up, the bootstrap script executes automatically:
1. Installs Python 3.11, pip, and Nginx.
2. Sets up `/opt/aerochat` with a virtual environment and installs `requirements.txt`.
3. Queries Cognito via AWS CLI (using the EC2 IAM instance profile) to fetch the app client secret dynamically.
4. Generates a cryptographically random `SECRET_KEY` and writes `/etc/aerochat.env`.
5. Configures systemd unit `/etc/systemd/system/aerochat.service` and starts Uvicorn.
6. Waits for the Elastic IP association to settle.
7. Installs Certbot and issues a trusted Let's Encrypt TLS certificate for the IP/domain using standalone ACME.
8. Configures `/etc/nginx/conf.d/aerochat.conf` with TLS certificate paths, reverse proxy pass, and WebSocket headers.
9. Sets up `/etc/systemd/system/aerochat-cert-renew.timer` to run cert renewal twice daily with automatic Nginx reloads.

---

### Updating Application Code on Live EC2

To deploy code updates to the running EC2 instance:
1. Connect to the EC2 instance via AWS Systems Manager (SSM) Session Manager or SSH:
   ```bash
   sudo -i
   cd /opt/aerochat
   ```
2. Update the application files (or pull from Git):
   ```bash
   git pull origin main
   ```
3. Restart the systemd service:
   ```bash
   systemctl restart aerochat.service
   systemctl status aerochat.service
   ```
4. Verify the update:
   ```bash
   curl -k https://127.0.0.1/health
   ```

---

## ☁️ 2. Alternative Setup: CloudFront + Docker on EC2

This setup is ideal for accounts leveraging CloudFront's free tier for HTTPS without custom certificates:

```
Browser --HTTPS/WSS--> CloudFront (*.cloudfront.net cert)
                          --HTTP:80--> EC2 (Docker: FastAPI + Redis)
                                         |--> DynamoDB (4 tables)
                                         |--> S3 (File attachments)
Cognito Hosted UI <-- OAuth2 login ----+
```

### Script Execution Flow
```bash
git clone https://github.com/adityaraj868/aerochat.git
cd aerochat/deploy

# 1. Provision DynamoDB tables & S3 Bucket
./01_dynamodb.sh
./02_s3.sh
export S3_BUCKET_NAME=<printed-bucket-name>

# 2. Provision IAM role and EC2 instance
./03_iam_ec2_role.sh
sleep 15
./04_launch_ec2.sh      # Prints ORIGIN_DOMAIN (ec2-xx-xx.compute.amazonaws.com)

# 3. Create CloudFront Distribution pointing to ORIGIN_DOMAIN
# Protocol: HTTP only, port 80
# Cache Policy: CachingDisabled
# Origin Request Policy: AllViewer
# Allowed HTTP Methods: GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE

export APP_BASE_URL=https://dxxxxxxxxxxxx.cloudfront.net

# 4. Set CORS and Cognito
./02_s3.sh              # Updates S3 CORS with APP_BASE_URL
COGNITO_DOMAIN_PREFIX=aerochat-yourname-123 ./05_cognito.sh

# 5. Start Container on EC2
# Connect via AWS SSM Session Manager:
sudo -i
cd /opt && git clone https://github.com/adityaraj868/aerochat.git && cd aerochat
cp .env.example .env
nano .env               # Fill in variables
docker compose up -d --build
```

---

## 🏢 3. Enterprise Reference Architecture: ECS Fargate + ALB

For production enterprise workloads requiring multi-container auto-scaling:
* **Container Registry**: Amazon ECR private repository.
* **Continuous Integration**: AWS CodeBuild builds Docker images via [buildspec.yml](buildspec.yml).
* **Compute**: AWS ECS Fargate runs tasks in private subnets across multiple Availability Zones.
* **Load Balancer**: AWS Application Load Balancer terminates HTTPS with Route 53 and ACM certificates.
* **Shared Cache**: AWS ElastiCache (Redis) manages Pub/Sub state sync across tasks.

Templates for building this pipeline are located in:
* [buildspec.yml](buildspec.yml): Build specifications for Docker image generation.
* [deploy/build-image-template.py](deploy/build-image-template.py): Automated CloudFormation generator for CodeBuild and ECR.

---

## 💻 4. Local Development

### With `uv` (Recommended)
```bash
# Clone repository
git clone https://github.com/adityaraj868/aerochat.git
cd aerochat

# Setup virtual environment and dependencies
uv venv
source .venv/bin/activate
uv pip install -r requirements.txt

# Configure environment
cp .env.example .env
# Set COOKIE_SECURE=false, APP_BASE_URL= (empty) in .env

# Run FastAPI server
uv run uvicorn main:app --host 127.0.0.1 --port 8000 --reload
```

### With Docker Compose
```bash
docker compose up --build
```
Open **[http://localhost](http://localhost)** in your browser.

---

## 🛠️ 5. Operational Verification & Troubleshooting

### Operational Runbook Commands
```bash
# Check service status on EC2
systemctl status aerochat.service
systemctl status nginx.service

# View live application logs
journalctl -u aerochat.service -f

# View Nginx access & error logs
tail -f /var/log/nginx/access.log
tail -f /var/log/nginx/error.log

# View bootstrap log (initial deployment)
cat /var/log/aerochat-bootstrap.log

# Test SSL certificate renewal dry-run
/opt/aerochat/certbot/bin/certbot renew --dry-run
```

### Troubleshooting Checklist

| Issue | Root Cause | Solution |
| :--- | :--- | :--- |
| **`redirect_mismatch` on Cognito login** | `APP_BASE_URL` in `.env` does not match the configured Cognito callback URL. | Ensure `APP_BASE_URL` equals `https://<DOMAIN_OR_IP>` (no trailing slash) and matches `Allowed Callback URLs` in the Cognito App Client. |
| **Browser redirects in an infinite login loop** | Session cookies rejected because `COOKIE_SECURE=true` over HTTP or domain mismatch. | For local testing over HTTP, set `COOKIE_SECURE=false` in `.env`. For production HTTPS, keep `COOKIE_SECURE=true`. |
| **`Unable to locate credentials` error** | EC2 instance profile not attached or IMDSv2 hop limit too restrictive. | Ensure the instance has `AerochatDirectHostRole` attached and IMDS hop limit is set to 2. |
| **S3 Upload CORS failure** | S3 bucket CORS does not list the current frontend origin. | Update the S3 CORS configuration with the exact origin URL (`https://<IP_OR_DOMAIN>`). |
| **WebSocket shows Disconnected** | Nginx or CloudFront not passing WebSocket upgrade headers. | In Nginx, ensure `Upgrade $http_upgrade` and `Connection $aerochat_connection` are set. In CloudFront, verify `AllViewer` origin request policy. |
| **Redis connection warning in logs** | Redis not running or cluster endpoint incorrect. | Standalone mode works automatically without Redis. For multi-container sync, ensure Redis is listening on `REDIS_CLUSTER_ENDPOINT`. |

---

## 🧹 6. Resource Cleanup (Teardown)

To avoid incurring ongoing AWS charges when you finish testing:
1. **CloudFormation Stacks**:
   * Delete stack `aerochat-demo-host` (terminates EC2 instance and releases Elastic IP).
   * Empty the S3 attachment bucket in the AWS console.
   * Delete stack `aerochat-demo` (deletes DynamoDB tables, S3 bucket, and Cognito User Pool).
2. **If using CloudFront / manual scripts**:
   * Disable and delete the CloudFront distribution.
   * Terminate any manual EC2 instances.
   * Delete IAM roles `chat-app-ec2-role` / `AerochatDirectHostRole`.
