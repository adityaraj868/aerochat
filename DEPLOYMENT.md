# Deploying to AWS (free-plan friendly)

> This is an earlier CloudFront and Docker deployment proposal. The live Aerochat site uses direct EC2 hosting with Nginx and a Let's Encrypt IP certificate. Follow [DEPLOYMENT_LOG.md](DEPLOYMENT_LOG.md) and [deploy/aws-direct-ec2-host.json](deploy/aws-direct-ec2-host.json) for the actual setup.

**Architecture used here** (chosen to stay cheap on a new AWS account's free credits):

```
Browser --HTTPS/WSS--> CloudFront (free *.cloudfront.net cert)
                          --HTTP:80--> EC2 (Docker: FastAPI app + Redis)
                                         |--> DynamoDB (4 tables)
                                         |--> S3 (file uploads, presigned URLs)
Cognito Hosted UI <-- OAuth2 login --> app
```

Why this and not ECS + ALB + ElastiCache (the design in README.md)? ALB, ElastiCache and Fargate/NAT are billed
continuously and burn through free credits fast. One small EC2 instance running Redis in Docker gives the same app
behaviour for a fraction of the cost. CloudFront provides HTTPS without buying a domain, which Cognito requires
(callback URLs must be HTTPS except localhost) and which the app's `Secure` cookie needs.
The ECS path (`buildspec.yml`) still works if you want it later; this guide doesn't cover it.

> **Free plan notes (accounts created after 15 Jul 2025):** you get credits (up to $200) for 6 months. Eligible EC2
> types include `t3.micro`, `t3.small`, `t4g.micro`, `t4g.small`. If the console blocks a service on the Free plan you can
> upgrade to the Paid plan and your remaining credits still apply. Create an **AWS Budget** alert anyway.
> **Delete everything** (Cleanup section) when finished.

## 0. Prerequisites
- AWS CLI v2 configured (`aws configure`) with an admin-ish user, or use **AWS CloudShell** (nothing to install).
- Pick ONE region and use it everywhere: `export AWS_DEFAULT_REGION=us-east-1`
- **Commit and push this updated repo to GitHub first** - the server clones it.

## 1. Create DynamoDB tables and the S3 bucket
```bash
git clone https://github.com/VaibhavGoyal14/fastapi-chat-app.git && cd fastapi-chat-app/deploy
./01_dynamodb.sh
./02_s3.sh                    # prints S3_BUCKET_NAME=...  (CORS comes later)
export S3_BUCKET_NAME=<the printed bucket name>
```

## 2. IAM role and EC2 instance
```bash
./03_iam_ec2_role.sh          # role: DynamoDB + S3 + SSM Session Manager (no keys stored on the server)
sleep 15                      # let IAM propagate
./04_launch_ec2.sh            # prints INSTANCE_ID and ORIGIN_DOMAIN (ec2-xx-xx.compute.amazonaws.com)
```
The script opens port 80 **only to CloudFront**, opens no SSH port, and sets IMDS hop-limit 2 (required so the app
inside Docker can read the instance role's credentials - without it you get "Unable to locate credentials").

## 3. CloudFront (gives you HTTPS)
Console -> CloudFront -> **Create distribution**:

| Setting | Value |
|---|---|
| Origin domain | the `ORIGIN_DOMAIN` printed above |
| Protocol | **HTTP only**, port 80 |
| Viewer protocol policy | Redirect HTTP to HTTPS |
| Allowed HTTP methods | **GET, HEAD, OPTIONS, PUT, POST, PATCH, DELETE** (needed for login + WebSocket) |
| Cache policy | **CachingDisabled** |
| Origin request policy | **AllViewer** (forwards cookies, query string, WebSocket upgrade headers) |
| WAF | Do not enable (extra cost) |

Wait ~5 minutes for status "Deployed", then copy the domain and set:
```bash
export APP_BASE_URL=https://dxxxxxxxxxxxx.cloudfront.net     # no trailing slash
```

## 4. S3 CORS and Cognito (both need APP_BASE_URL)
```bash
./02_s3.sh                                                  # re-run: now applies CORS
COGNITO_DOMAIN_PREFIX=mychat-yourname-123 ./05_cognito.sh   # unique, lowercase, no "aws"/"cognito" in it
```
The Cognito script prints four lines (`COGNITO_USER_POOL_ID`, `COGNITO_APP_CLIENT_ID`, `COGNITO_APP_CLIENT_SECRET`,
`COGNITO_DOMAIN`). Keep them for the next step.

## 5. Start the app on the server
Console -> EC2 -> select `chat-app` -> **Connect -> Session Manager** (wait ~2 min after launch for the bootstrap
script to finish; check with `ls /var/log/chat-bootstrap.done`).
```bash
sudo -i
cd /opt && git clone https://github.com/VaibhavGoyal14/fastapi-chat-app.git && cd fastapi-chat-app
cp .env.example .env
nano .env        # fill in every value; SECRET_KEY = output of: openssl rand -hex 32
docker compose up -d --build
docker compose logs -f app        # expect "Real AWS clients initialized" and "Redis connection successful"
curl localhost/health             # {"status":"ok"}
```

## 6. Test
1. Open `APP_BASE_URL` -> redirected to the Cognito login page -> **Sign up** (email verification code) -> you land on `/chat`.
2. Sign up a second user in a private window.
3. Each user opens `APP_BASE_URL/api/me` to read their `user_id`; enter the other's ID in "Start new chat".
4. Send messages and a file under 2 MB. Free users are capped at 50 messages (set `is_premium` to `true` on the user's
   item in the `WebSocketUsers` table to lift the cap).

## Updating later
Push to GitHub, then on the server: `cd /opt/fastapi-chat-app && ./deploy/update.sh`

## Troubleshooting
| Symptom | Cause / fix |
|---|---|
| `redirect_mismatch` on login | `APP_BASE_URL` in `.env` must exactly equal the Cognito callback origin (`https://...cloudfront.net`, no slash). |
| Login loops back to `/login` | Cookies blocked: confirm `COOKIE_SECURE=true` and you are on the https URL, not the EC2 address. |
| `Unable to locate credentials` | Instance was launched without the profile or hop limit 2. Use `04_launch_ec2.sh`. |
| Upload fails in browser (CORS) | Re-run `02_s3.sh` with `APP_BASE_URL` set. |
| 502/504 from CloudFront | App not running (`docker compose ps`), or SG missing the CloudFront prefix-list rule. |
| WebSocket shows "Disconnected" | CloudFront behavior must allow all HTTP methods + AllViewer origin request policy. |
| Container exits immediately | `SECRET_KEY` missing in `.env` (the app now refuses to start without it). |

## Cleanup (stop all charges)
Terminate the EC2 instance; disable then delete the CloudFront distribution; delete the Cognito user pool; empty and
delete the S3 bucket; delete the 4 DynamoDB tables; delete IAM role/profile `chat-app-ec2-role` and the `chat-app-sg`
security group.

## Local development
```bash
cp .env.example .env     # set COOKIE_SECURE=false, leave APP_BASE_URL empty, add http://localhost:8000/authorize
                         # to the Cognito callback URLs
docker compose up --build   # then open http://localhost (port 80)
```
