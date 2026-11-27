# ⚡ AeroChat

<div align="center">

**High-Throughput, Cloud-Native Distributed Real-Time Chat Engine**

[![FastAPI](https://img.shields.io/badge/FastAPI-005571?style=for-the-badge&logo=fastapi)](https://fastapi.tiangolo.com/)
[![Python](https://img.shields.io/badge/Python-3.11+-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://www.python.org/)
[![AWS ECS Fargate](https://img.shields.io/badge/AWS_ECS-Fargate-FF9900?style=for-the-badge&logo=amazonecs&logoColor=white)](https://aws.amazon.com/fargate/)
[![Redis](https://img.shields.io/badge/Redis-ElastiCache-DC382D?style=for-the-badge&logo=redis&logoColor=white)](https://redis.io/)
[![DynamoDB](https://img.shields.io/badge/Amazon-DynamoDB-4053D6?style=for-the-badge&logo=amazondynamodb&logoColor=white)](https://aws.amazon.com/dynamodb/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=for-the-badge)](LICENSE)

<br/>

<p align="center">
  <b>AeroChat</b> is an enterprise-ready, distributed real-time messaging platform designed for high concurrency, sub-millisecond Pub/Sub delivery, and elastic horizontal auto-scaling on AWS.
</p>

</div>

---

## 📑 Table of Contents
- [Overview](#-overview)
- [Key Features](#-key-features)
- [System Architecture](#-system-architecture)
  - [Distributed WebSocket Flow](#distributed-websocket-flow)
  - [Why FastAPI & Redis Pub/Sub?](#why-fastapi--redis-pubsub)
- [Data Modeling (DynamoDB)](#-data-modeling-dynamodb)
- [Cloud Infrastructure (AWS)](#-cloud-infrastructure-aws)
  - [Component Breakdown](#component-breakdown)
  - [Security & IAM Posture](#security--iam-posture)
  - [CI/CD Pipeline](#cicd-pipeline)
- [Configuration](#-configuration)
- [Local Development & Setup](#-local-development--setup)
  - [Prerequisites](#prerequisites)
  - [Setup with uv](#setup-with-uv)
  - [Local Environment Flags](#local-environment-flags)
- [Roadmap & Enhancements](#-roadmap--enhancements)
- [License](#-license)

---

## 📖 Overview

Standard WebSocket chat servers keep client connections and state inside the memory of a single container process. When traffic surges, horizontal scaling breaks because a user on **Server A** cannot message a recipient on **Server B**.

**AeroChat** decouples active connection state from application logic:
- **FastAPI** handles thousands of persistent full-duplex WebSocket connections per node.
- **Amazon ElastiCache (Redis)** functions as a distributed cross-container Pub/Sub backbone.
- **Amazon ECS (Fargate)** provides automated, serverless container orchestration behind an Application Load Balancer (ALB).
- **Amazon DynamoDB & S3** provide single-digit millisecond state persistence and pre-signed media transfers.

---

## ✨ Key Features

- ⚡ **Real-Time Bidirectional Messaging**: Low-latency communication over full-duplex WebSockets.
- 🌐 **Elastic Multi-Node Scaling**: Effortless horizontal scale-out across Fargate tasks via Redis Pub/Sub channels.
- 📁 **Zero-Load File Transfers**: Direct browser-to-S3 media upload and download via secure **AWS S3 Presigned URLs**.
- 🛡️ **Enterprise Authentication**: User registration, login, and token issuance handled via **Amazon Cognito** (User Pools & Hosted UI).
- 💾 **Sub-10ms History Persistence**: Conversation indexing and message storage backed by partitioned **Amazon DynamoDB** tables.
- ⏱️ **Auto-Expiring Sessions**: Stateful tokens managed through DynamoDB **TTL (Time-To-Live)** keys without heavy JWT payload bloat.
- 💎 **Tiered Access Control**: Built-in logic for membership quotas (Free tier rate limiting vs. Premium unlimited messaging).

---

## 🏗 System Architecture

### Distributed WebSocket Flow

```mermaid
sequenceDiagram
    autonumber
    actor Alice as Alice (Client A)
    participant ALB as Application Load Balancer
    participant NodeA as ECS Task 1 (FastAPI)
    participant Redis as ElastiCache (Redis Pub/Sub)
    participant NodeB as ECS Task 2 (FastAPI)
    participant DDB as Amazon DynamoDB
    actor Bob as Bob (Client B)

    Alice->>ALB: WebSocket Connect (wss://)
    ALB->>NodeA: Upgrade Connection
    Bob->>ALB: WebSocket Connect (wss://)
    ALB->>NodeB: Upgrade Connection

    Note over Alice,NodeA: Alice sends message to Bob
    Alice->>NodeA: {"action": "send_message", "recipient": "Bob", "content": "Hello!"}
    
    par Async Persistence & Broadcast
        NodeA->>DDB: Save Message to ChatMessages
        NodeA->>Redis: PUBLISH chat_channel {"to": "Bob", "from": "Alice", "msg": "Hello!"}
    end

    Redis-->>NodeB: Broadcast payload to subscriber
    NodeB->>Bob: WebSocket Frame: {"from": "Alice", "content": "Hello!"}
```

### Why FastAPI & Redis Pub/Sub?
* **Async Concurrency**: FastAPI leverages Python's `asyncio` and the ASGI standard (Uvicorn), maintaining persistent TCP connections with minimal CPU and memory footprints.
* **Stateless Multi-Container Routing**: In an ECS Fargate cluster, tasks scale dynamically. Redis ensures that every node only needs to listen to a shared message bus to route incoming messages to its locally connected sockets.

---

## 💾 Data Modeling (DynamoDB)

The database schema is purposefully split into four access-pattern-optimized DynamoDB tables:

| Table Name | Partition Key (PK) | Sort Key (SK) | Description & Key Attributes |
| :--- | :--- | :--- | :--- |
| **`WebSocketUsers`** | `user_id` (String) | — | User profiles, membership tier (`is_premium`), message counters, and active chat lists. |
| **`ChatSessions`** | `chat_id` (String: `UserA::CHAT::UserB`) | — | Inbox / room metadata, participant arrays, and last active preview snippet. |
| **`ChatMessages`** | `chat_id` (String) | `timestamp` (ISO 8601) | Chronological chat history supporting ordered paginated queries. |
| **`UserSessions`** | `session_id` (UUID) | — | Secure server-side sessions linked to Cognito tokens with automatic DynamoDB **TTL** expiration. |

---

## ☁️ Cloud Infrastructure (AWS)

```mermaid
graph TD
    Client[Web Browser / Mobile Client] -->|HTTPS / WSS| Route53[Amazon Route 53]
    Route53 --> ALB[Application Load Balancer + ACM SSL]
    
    subgraph VPC [AWS VPC - Private Subnets]
        ALB --> ECS1[ECS Fargate Task 1]
        ALB --> ECS2[ECS Fargate Task 2]
        
        ECS1 <-->|Pub/Sub Sync| Redis[(Amazon ElastiCache Redis)]
        ECS2 <-->|Pub/Sub Sync| Redis
        
        ECS1 --> Dynamo[(Amazon DynamoDB)]
        ECS2 --> Dynamo
    end

    Client -.->|Direct Upload via Presigned URL| S3[(Amazon S3 Bucket)]
    Client <-->|OAuth2 Authentication| Cognito[Amazon Cognito User Pool]
    
    subgraph CI_CD [Deployment & Secrets]
        SSM[AWS SSM Parameter Store] -.->|Inject Env| ECS1
        SSM -.->|Inject Env| ECS2
        CodeBuild[AWS CodeBuild] -->|Push Container| ECR[Amazon ECR]
        ECR -->|Deploy| ECS1
    end
```

### Component Breakdown
* **Compute**: AWS ECS Fargate runs serverless Docker containers across multiple Availability Zones.
* **Networking**: AWS ALB manages TLS termination, health-checks, and connection draining for WebSocket handshakes.
* **Media Storage**: S3 handles media offloading; the server never buffers large binary files, issuing time-bounded Presigned PUT/GET URLs instead.
* **Secrets**: Managed via **AWS Systems Manager (SSM) Parameter Store** under strict IAM policies.

### Security & IAM Posture
AeroChat enforces the principle of least privilege using separated IAM roles:
1. **Task Execution Role**: Used by the ECS agent to pull Docker images from Amazon ECR and send container logs to Amazon CloudWatch.
2. **Task Role**: Granular runtime application permissions:
   - Scoped `dynamodb:*` actions restricted to the application's table ARNs.
   - Restricted `s3:PutObject` and `s3:GetObject` on the chat media bucket.
   - Cognito IDP read access for token verification.

---

## 🔧 Configuration

All credentials and dynamic configurations are resolved via AWS SSM Parameter Store in production, or environment variables in development:

| Variable | Description | Example / Default |
| :--- | :--- | :--- |
| `AWS_DEFAULT_REGION` | Target AWS region | `us-east-1` |
| `COGNITO_USER_POOL_ID` | Amazon Cognito User Pool identifier | `us-east-1_xxxxxxxxx` |
| `COGNITO_APP_CLIENT_ID` | App Client ID for authentication | `3n8bc...` |
| `COGNITO_APP_CLIENT_SECRET`| App Client Secret for secure OAuth flows | `secret...` |
| `COGNITO_DOMAIN` | Cognito Hosted UI domain prefix | `auth.yourdomain.com` |
| `S3_BUCKET_NAME` | Dedicated S3 bucket for chat media | `aerochat-media-bucket` |
| `REDIS_CLUSTER_ENDPOINT`| Redis endpoint URL (supports `rediss://`) | `localhost:6379` |
| `SECRET_KEY` | Symmetric key for signing session cookies | Secure random string |

---

## 💻 Local Development & Setup

### Prerequisites
1. **Python 3.11+**
2. **[uv](https://github.com/astral-sh/uv)** (recommended) or standard `pip`
3. A running local or remote **Redis** instance (`redis://localhost:6379`)
4. Access to provisioned AWS test resources (DynamoDB tables & Cognito pool)

### Setup with uv

```bash
# 1. Clone the repository
git clone git@github.com:adityaraj868/aerochat.git
cd aerochat

# 2. Create and activate a virtual environment with uv
uv venv
source .venv/bin/activate  # On Windows: .venv\Scripts\activate

# 3. Install dependencies
uv pip install -r requirements.txt

# 4. Start the development server
uv run python main.py
```

*(Alternatively, standard pip: `pip install -r requirements.txt && python main.py`)*

### Local Environment Flags
When developing locally over plain HTTP:
* Ensure cookie flags in `main.py` (`secure=False`, `samesite="Lax"`) match non-HTTPS local environments.
* Update `CONFIG.wsUrl` in `client.html` to point to `ws://localhost:8000/ws`.

---

## 🚀 Roadmap & Enhancements

- [x] Multi-node Redis Pub/Sub WebSocket synchronization
- [x] Cognito OAuth2 + DynamoDB session storage
- [x] S3 presigned URL direct file sharing
- [ ] **Infrastructure as Code (IaC)**: Complete Terraform / OpenTofu modules for 1-click cloud provisioning
- [ ] **Zero-Cost Local Emulation**: Native LocalStack integration with Docker Compose
- [ ] **Event-Driven Media Processing**: Async thumbnail generation via S3 Event Notifications → AWS Lambda
- [ ] **Observability**: OpenTelemetry instrumentation with AWS X-Ray and Prometheus metrics

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).
