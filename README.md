# 🚀 AeroChat — Cloud-Native Real-Time Chat Platform

[![FastAPI](https://img.shields.io/badge/FastAPI-0.100+-009688.svg?style=flat&logo=FastAPI&logoColor=white)](https://fastapi.tiangolo.com)
[![Python](https://img.shields.io/badge/Python-3.11%20%7C%203.12-3776AB.svg?style=flat&logo=Python&logoColor=white)](https://www.python.org/)
[![AWS](https://img.shields.io/badge/AWS-EC2%20%7C%20DynamoDB%20%7C%20S3%20%7C%20Cognito-FF9900.svg?style=flat&logo=Amazon-AWS&logoColor=white)](https://aws.amazon.com/)
[![WebSockets](https://img.shields.io/badge/WebSockets-Real--Time-blue.svg?style=flat)](https://developer.mozilla.org/en-US/docs/Web/API/WebSockets_API)
[![Redis](https://img.shields.io/badge/Redis-Pub%2FSub-DC382D.svg?style=flat&logo=Redis&logoColor=white)](https://redis.io/)
[![uv](https://img.shields.io/badge/Package%20Manager-uv-DE5FE9.svg?style=flat)](https://github.com/astral-sh/uv)

A robust, cloud-native real-time WebSocket chat application built with **FastAPI** (Python), backed by **Amazon DynamoDB**, **Amazon S3**, **Amazon Cognito**, and **Redis Pub/Sub**.

---

### 🌐 Live Deployment Status

* **Live Demo URL**: [https://65.1.51.172/](https://65.1.51.172/)
* **Hosting Region**: AWS Mumbai (`ap-south-1`)
* **Compute**: Amazon EC2 (`t3.small`) with Elastic IP and encrypted gp3 storage
* **Reverse Proxy & SSL**: Nginx with automated Let's Encrypt TLS certificate (ACME shortlived IP certificate)
* **Auth**: Amazon Cognito User Pool with Hosted UI and OAuth2 authorization code flow
* **Databases & Storage**: 4 DynamoDB tables (`WebSocketUsers`, `ChatSessions`, `ChatMessages`, `UserSessions`) & private Amazon S3 bucket for media attachments
* **Deployment Details**: See [DEPLOYMENT.md](DEPLOYMENT.md) and the operational log in [DEPLOYMENT_LOG.md](DEPLOYMENT_LOG.md).

---

## 🏛️ System Architecture

AeroChat supports two operational architectures:
1. **Live Production Architecture (Single-Host EC2)**: Built for budget-conscious, high-efficiency, stoppable deployment with CloudFormation, Nginx, Let's Encrypt TLS, and managed AWS data services.
2. **Horizontal Scaling Reference Architecture (ECS Fargate + ALB + ElastiCache)**: Designed for high-concurrency enterprise workloads distributing WebSocket connections across multiple serverless container tasks synchronized via a Redis Pub/Sub message broker.

```
+--------------------------------------------------------------------------------------------------+
|                                    1. LIVE DEMO ARCHITECTURE                                     |
|                                                                                                  |
|   +----------+  HTTPS / WSS   +--------------------------- Amazon EC2 (t3.small) -------------+  |
|   |          | -------------> |                                                               |  |
|   |  Client  |                |   +-----------------------+     +--------------------------+  |  |
|   | (Browser)| <------------- |   |  Nginx Reverse Proxy  | --> | FastAPI (Uvicorn) App    |  |  |
|   +----+-----+                |   |  - TLS Termination    |     | - WebSocket Manager      |  |  |
|        |                      |   |  - WS Upgrade Header  |     | - Auth & Token Validator |  |  |
|        |                      |   |  - Let's Encrypt ACME |     | - Message Handlers       |  |  |
|        |                      |   +-----------------------+     +------------+-------------+  |  |
|        | OAuth2               +----------------------------------------------|----------------+  |
|        | Hosted UI                                                           |                   |
|        v                                      +------------------------------+--------+          |
|   +-----------------+                         v                      v                v          |
|   | Amazon Cognito  |                +----------------+     +----------------+   +----------+    |
|   | User Pool & JWT |                | Amazon DynamoDB|     |   Amazon S3    |   |  Redis   |    |
|   +-----------------+                | (4 NoSQL Tables|     | (Presigned URLs|   | (Local / |    |
|                                      |  Profiles/Logs)|     |  Private Data) |   | Cluster) |    |
|                                      +----------------+     +----------------+   +----------+    |
+--------------------------------------------------------------------------------------------------+
```

```
+--------------------------------------------------------------------------------------------------+
|                            2. HORIZONTAL MULTI-CONTAINER ARCHITECTURE                            |
|                                                                                                  |
|               +-----------------------+                                                          |
|               |  Client A (Browser)   |                                                          |
|               +-----------+-----------+                                                          |
|                           | WSS                                                                  |
|                           v                                                                      |
|               +-----------------------+                                                          |
|               |   AWS ALB (Port 443)  |                                                          |
|               +-----------+-----------+                                                          |
|                           |                                                                      |
|             +-------------+-------------+                                                        |
|             |                           |                                                        |
|             v                           v                                                        |
|   +-------------------+       +-------------------+                                              |
|   | ECS Task (App 1)  |       | ECS Task (App 2)  |                                              |
|   +---------+---------+       +---------+---------+                                              |
|             ^                           ^                                                        |
|             |   Redis Pub/Sub Channel   |                                                        |
|             +---------> [ ElastiCache ] <+                                                       |
|                                                                                                  |
|   All Tasks connect to: Amazon DynamoDB (Data) + Amazon S3 (Files) + Amazon Cognito (Auth)       |
+--------------------------------------------------------------------------------------------------+
```

---

## ✨ Key Features & Technical Highlights

* **Real-Time Bidirectional Messaging**: Native WebSockets handled by FastAPI's asynchronous event loop (`async/await`) and Uvicorn.
* **Secure Direct S3 File Sharing**: Browser requests time-limited S3 Presigned URLs for attachments (<2MB), uploading files directly to S3 without saturating backend memory or WebSocket bandwidth.
* **Automated Attachment History Resolution**: Dynamic presigned download URL generation when loading chat history, ensuring secure media delivery without making bucket contents public.
* **Strict Authorization & Room Isolation**:
  * Users can only fetch history and send messages/files in chats where they are verified participants.
  * Direct uploads are strictly restricted to `uploads/{user_id}/` prefixes.
* **Robust Cognito Token Verification**:
  * RS256 JWKS public-key signature decoding.
  * Explicit validation of `token_use="access"`, `client_id`, expiration (`exp`), and issuer (`iss`).
* **Session State Management**: Secure, HTTPOnly, SameSite cookie architecture with DynamoDB session storage (`UserSessions` table) and automatic expiration via DynamoDB Time-To-Live (TTL).
* **Cross-Container State Sync & Fallback**:
  * Multi-container environments route messages seamlessly using Redis Pub/Sub (`chat_broadcast` channel).
  * **Graceful Degradation**: If Redis is offline or unconfigured, the server operates reliably in standalone mode without crashing WebSocket listeners.
* **Client-Side Defense-in-Depth**: Automatic HTML entity escaping for all user-provided strings (usernames, message content, attachment names) preventing Cross-Site Scripting (XSS).
* **Tiered Membership Model**: Free tier enforced with rate limiting (50 messages cap), upgradeable to Premium (`is_premium=True` in DynamoDB).

---

## ☁️ AWS Services & Cloud Architecture

| AWS Service | Role in AeroChat |
| :--- | :--- |
| **Amazon EC2 (`t3.small`)** | Host for the live application, Nginx reverse proxy, and local service orchestration in Mumbai (`ap-south-1`). |
| **Amazon DynamoDB** | Ultra-low latency NoSQL database storing user profiles, chat session metadata, message history, and user sessions. |
| **Amazon S3** | Private object storage for chat attachments with CORS configuration and Presigned URL generation. |
| **Amazon Cognito** | User identity management, registration, email verification, and OAuth2 JWT authentication. |
| **AWS CloudFormation** | Declarative Infrastructure-as-Code templates for application services (`application-services.json`) and direct EC2 hosting (`aws-direct-ec2-host.json`). |
| **AWS IAM** | Granular least-privilege policies for instance roles and application permissions (SSM, DynamoDB, S3, Cognito). |
| **Amazon ElastiCache / Redis** | Distributed message broker enabling real-time WebSocket state synchronization across horizontally scaled nodes. |
| **Amazon ECS & ALB** *(Reference Architecture)* | Serverless container hosting on Fargate with Application Load Balancer SSL termination. |

---

## 🗄️ DynamoDB Data Model

AeroChat utilizes **4 specialized DynamoDB tables** optimized for high-throughput, single-digit millisecond latency access patterns:

### 1. `WebSocketUsers` (User Profiles & Rate Limiting)
* **Partition Key (PK)**: `user_id` (String - Cognito Sub UUID)
* **Attributes**:
  * `username`: User display name
  * `email`: User email address
  * `active_chat_ids`: List of active chat IDs the user is part of
  * `message_count`: Total messages sent (for free-tier throttling)
  * `is_premium`: Boolean flag indicating premium membership

### 2. `ChatSessions` (Room & Inbox Metadata)
* **Partition Key (PK)**: `chat_id` (String, format: `UserA::CHAT::UserB` or `chat_<uuid>`)
* **Attributes**:
  * `user_ids`: List of participating `user_id`s
  * `participants_username`: List of participant display names
  * `last_message_content`: Preview text of the most recent message
  * `last_message_timestamp`: ISO-8601 timestamp for inbox ordering

### 3. `ChatMessages` (Message History)
* **Partition Key (PK)**: `chat_id` (String)
* **Sort Key (SK)**: `timestamp` (String, ISO-8601)
* **Attributes**:
  * `sender_id`: User ID of sender
  * `username`: Sender display name
  * `message_type`: `"text"` or `"file"`
  * `content`: Text message or S3 object key
  * `filename`: Original file name (for file attachments)

### 4. `UserSessions` (Session Storage)
* **Partition Key (PK)**: `session_id` (String - UUID)
* **Attributes**:
  * `access_token`: Encrypted/stored Cognito access JWT
  * `user_id`: Cognito Sub ID
  * `ttl`: Unix timestamp for DynamoDB TTL automatic deletion

---

## 🔧 Environment Configuration

AeroChat reads configuration from environment variables or a local `.env` file. An annotated template is provided in [.env.example](.env.example).

| Variable | Description | Default / Example |
| :--- | :--- | :--- |
| `SECRET_KEY` | Hex key to encrypt session cookies (generate via `openssl rand -hex 32`) | *Required* |
| `COGNITO_REGION` | AWS region where Cognito User Pool resides | `ap-south-1` |
| `AWS_DEFAULT_REGION` | AWS region for DynamoDB and S3 operations | `ap-south-1` |
| `COGNITO_USER_POOL_ID` | Amazon Cognito User Pool ID | `ap-south-1_xxxxxxxxx` |
| `COGNITO_APP_CLIENT_ID` | Cognito App Client ID | `xxxxxxxxxxxxxxxxxxxxxxxxxx` |
| `COGNITO_APP_CLIENT_SECRET` | Cognito App Client Secret | *Required for OAuth exchange* |
| `COGNITO_DOMAIN` | Cognito Hosted UI domain prefix or full domain | `your-domain-prefix` |
| `S3_BUCKET_NAME` | S3 bucket for private chat file uploads | `aerochat-attachments-...` |
| `APP_BASE_URL` | Public origin without trailing slash (leave blank for localhost) | `https://65.1.51.172` |
| `COOKIE_SECURE` | Set to `false` for local HTTP, `true` for production HTTPS | `false` (local) / `true` (prod) |
| `REDIS_CLUSTER_ENDPOINT` | Redis connection endpoint URL | `redis://localhost:6379` |

> [!NOTE]
> Setting `COOKIE_SECURE=false` in `.env` allows the login session cookies to function over local HTTP without modifying any application code.

---

## 💻 Installation & Local Development

We recommend using **[uv](https://github.com/astral-sh/uv)**, an extremely fast Python package and environment manager.

### 1. Clone the Repository
```bash
git clone https://github.com/adityaraj868/aerochat.git
cd aerochat
```

### 2. Set Up Python Environment

#### Using `uv` (Recommended)
```bash
# Create virtual environment
uv venv

# Activate environment
source .venv/bin/activate       # macOS / Linux
# or: .venv\Scripts\activate     # Windows

# Install pinned dependencies
uv pip install -r requirements.txt
```

<details>
<summary>Alternative: Standard Python <code>venv</code></summary>

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```
</details>

### 3. Configure Local `.env`
Copy `.env.example` to `.env`:
```bash
cp .env.example .env
```
Fill in your AWS resource credentials. For local development:
* Set `COOKIE_SECURE=false`
* Leave `APP_BASE_URL=` empty (the client in `client.html` automatically detects `ws://localhost:8000/ws`)
* Generate a random secret:
  ```bash
  python3 -c 'import secrets; print("SECRET_KEY=" + secrets.token_hex(32))'
  ```

### 4. Start Local Redis (Optional)
If you want multi-instance state sync locally, launch Redis:
```bash
docker run -d --name aerochat-redis -p 6379:6379 redis:alpine
```
*(If Redis is not running, AeroChat will run in standalone single-instance mode without errors.)*

### 5. Run the Application
```bash
# Using uv:
uv run uvicorn main:app --host 127.0.0.1 --port 8000 --reload

# Or directly:
python main.py
```
Open your browser to: **[http://localhost:8000](http://localhost:8000)**

---

## 🐳 Docker & Container Orchestration

AeroChat includes a multi-service [docker-compose.yml](docker-compose.yml) bundling the FastAPI application and Redis:

```bash
# Build and run containers
docker compose up --build

# Run in background
docker compose up -d

# View logs
docker compose logs -f app
```

Access the containerized application at **[http://localhost](http://localhost)** (port 80).

---

## 🚢 Cloud Deployment

AeroChat features automated infrastructure provisioning and deployment templates:

* **Live Direct EC2 CloudFormation**:
  * [deploy/application-services.json](deploy/application-services.json): Provisions DynamoDB tables, S3 bucket, and Cognito User Pool.
  * [deploy/aws-direct-ec2-host.json](deploy/aws-direct-ec2-host.json): Launches EC2 `t3.small` with Elastic IP, IAM roles, and bootstrap automation.
  * [deploy/ec2-host-bootstrap.sh](deploy/ec2-host-bootstrap.sh): Automates Nginx reverse proxy, Let's Encrypt TLS certificates, systemd services, and cert auto-renewal.
* **Deployment Guide**: Read [DEPLOYMENT.md](DEPLOYMENT.md) for step-by-step instructions.
* **Operational Log**: Read [DEPLOYMENT_LOG.md](DEPLOYMENT_LOG.md) for real-world deployment notes and verification steps.
* **Roadmap & Improvements**: Read [IMPROVEMENTS.md](IMPROVEMENTS.md) for architectural enhancements and learning goals.

---

## 🔒 Security & Best Practices

1. **Principle of Least Privilege**: IAM roles are scoped to explicit table ARNs, S3 bucket prefixes, and Cognito operations.
2. **Credential Safety**: No AWS access keys or passwords are stored on EC2 instances; the host assumes an attached IAM role via IMDSv2.
3. **Defense-in-Depth Authentication**: JWT tokens are verified using cryptographic RS256 JWKS validation, asserting `token_use="access"` and verifying app client IDs.
4. **Data Isolation**: Application-layer checks guarantee that users cannot read or write messages to chats they do not belong to.
5. **Secure Object Storage**: S3 buckets are 100% private. File sharing is mediated entirely through short-lived presigned URLs.

---

## 📄 License
This project is licensed under the MIT License.
