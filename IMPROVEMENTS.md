# Real-Time Cloud-Native Chat Platform: Project & Learning Roadmap

A comprehensive, phase-by-phase roadmap to transform this project from a starter reference architecture into a **production-grade, resume-defining cloud engineering project**, while mastering **WebSockets**, **distributed systems**, and **AWS cloud infrastructure**.

---

## 📑 Table of Contents
1. [Core Learning Goals: Mastering WebSockets & Real-Time Systems](#1-core-learning-goals-mastering-websockets--real-time-systems)
2. [Phase 1: Application & WebSocket Enhancements](#phase-1-application--websocket-enhancements)
3. [Phase 2: Local Development & Zero-Cost Cloud Emulation (LocalStack)](#phase-2-local-development--zero-cost-cloud-emulation-localstack)
4. [Phase 3: Infrastructure as Code (Terraform)](#phase-3-infrastructure-as-code-terraform)
5. [Phase 4: Event-Driven Serverless Integration (S3 → Lambda)](#phase-4-event-driven-serverless-integration-s3--lambda)
6. [Phase 5: Observability, Monitoring & Distributed Tracing](#phase-5-observability-monitoring--distributed-tracing)
7. [Phase 6: Testing & Production CI/CD Pipeline](#phase-6-testing--production-cicd-pipeline)
8. [Resume Portfolio Guide & Interview Preparation](#resume-portfolio-guide--interview-preparation)

---

## 1. Core Learning Goals: Mastering WebSockets & Real-Time Systems

Before adding new cloud infrastructure, understand the core mechanics that make real-time distributed communication work:

### Key WebSocket Concepts to Understand
- **HTTP Upgrade Handshake**: How the client starts with an HTTP GET with headers `Upgrade: websocket` and `Connection: Upgrade`, and the server responds with `101 Switching Protocols`.
- **Full-Duplex Persistent TCP Connection**: Unlike standard REST (short request/response cycle), WebSockets maintain an open bidirectional TCP connection.
- **Connection Statefulness**: The web server holds memory of each open socket. If the server crashes or autoscales down, all connected sockets on that instance drop.
- **Why Multi-Instance WebSockets Need a Message Broker (Redis)**:
  ```
  User Alice (on Task/Container 1) ---> sends message to Bob
  Bob is connected to (Task/Container 2)
  Container 1 publishes message to Redis Pub/Sub channel "chat_broadcast"
  Container 2 is subscribed to "chat_broadcast", receives payload, and pushes to Bob's socket
  ```
- **Heartbeats (Ping/Pong)**: Detecting dropped connections (e.g., client loses WiFi or mobile network without cleanly sending a TCP FIN/RST packet).

---

## ✅ Completed Enhancements: Production & Security Hardening (Shipped)

The following critical stability, security, and cloud deployment improvements have been successfully implemented:

- [x] **Strict Chat Membership Authorization**: Both the REST history API (`/api/chats/{chat_id}/messages`) and WebSocket message dispatch verify participant membership before returning data or forwarding messages.
- [x] **Cognito Access Token Claims Verification**: RS256 token verification enforcing `token_use="access"`, `client_id`, expiration (`exp`), and issuer (`iss`).
- [x] **Secure Attachment Downloads in History**: Dynamic S3 presigned URL generation for file attachments when loading message history.
- [x] **S3 Upload Sandboxing**: File upload confirmation enforces prefix scoping (`uploads/{user_id}/`).
- [x] **Cross-Site Scripting (XSS) Prevention**: Frontend client (`client.html`) escapes HTML entities across usernames, message content, and filenames.
- [x] **Resilient Redis Pub/Sub**: Single-instance / standalone mode functions gracefully without throwing unhandled exceptions if Redis is unreachable.
- [x] **Configurable Cookie Security**: Environment variable `COOKIE_SECURE` toggles HTTP-compatible cookies for local dev (`false`) vs. secure cookies for production HTTPS (`true`) without touching code.
- [x] **Automated EC2 CloudFormation Deployment**: Production-grade stack provisioning single-host EC2 with Nginx, Let's Encrypt TLS (ACME IP certificate), and automated renewal timers.

---

## Phase 1: Application & WebSocket Enhancements

These additions elevate the functionality from a basic text exchange to a full modern chat application.

### 1.1 Connection Resilience & Reconnection Strategy
- [ ] **Client Heartbeat (Ping/Pong)**: Configure client-side ping intervals (e.g. every 30 seconds). If no pong is received within 10 seconds, trigger reconnect.
- [ ] **Exponential Backoff Reconnect**: Implement reconnection in `client.html` with jitter (`reconnectDelay = min(1000 * 2^attempts + rand(), 30000)`).
- [ ] **Message Synchronization on Reconnect**: When a user reconnects after being offline, fetch messages missed since `last_received_timestamp`.

### 1.2 Presence & Typing Indicators (Redis-Powered)
- [ ] **Online/Offline Status**: Use Redis key expiration (TTL):
  - When user connects: `SET presence:{user_id} "online" EX 60`.
  - Client sends heartbeat every 30s to refresh TTL.
  - When socket disconnects: `DEL presence:{user_id}` and publish an offline event.
- [ ] **Typing Indicators**: Ephemeral notifications over Redis Pub/Sub without saving to DynamoDB (so database writes aren't wasted on temporary typing status).

### 1.3 Read Receipts & Message Status
- [ ] Add message statuses: `SENT` (saved in DynamoDB), `DELIVERED` (received by recipient's client), and `READ` (active chat window focused).

### 1.4 Rate Limiting & Abuse Prevention
- [ ] Implement a **Redis Sliding Window Rate Limiter** inside `main.py`:
  - Limit clients to e.g. 5 messages/second to prevent WebSocket flooding and spam attacks.

---

## Phase 2: Local Development & Zero-Cost Cloud Emulation (LocalStack)

Currently, the application requires real AWS credentials and resources even for local development. Creating a fully isolated local stack eliminates AWS bills during development and makes the repository 100% runnable for anyone viewing your code on GitHub.

### 2.1 Docker Compose Architecture (`docker-compose.yml`)
Create a root `docker-compose.yml` containing:
1. **LocalStack (`localstack/localstack:latest`)**: Emulates DynamoDB, S3, and Cognito locally.
2. **Redis (`redis:7-alpine`)**: Local Pub/Sub broker.
3. **App (`aerochat`)**: Mounted with live code reloading.
4. **Init Script (`setup-localstack.sh`)**: Automatically executed on startup to create tables, buckets, and seeds test users.

### 2.2 Table & Bucket Automation
Create a startup script that provisions:
- DynamoDB Tables: `WebSocketUsers`, `ChatSessions`, `ChatMessages`, `UserSessions`.
- S3 Bucket: `local-chat-uploads` with local CORS configuration.

---

## Phase 3: Infrastructure as Code (Terraform)

*This is one of the highest-impact additions for a cloud computing resume.*

Instead of manually creating AWS resources in the AWS Management Console, define the entire infrastructure declaratively in a `terraform/` directory.

### 3.1 Recommended Terraform Structure
```
terraform/
├── environments/
│   ├── dev/
│   │   ├── main.tf
│   │   └── terraform.tfvars
│   └── prod/
│       ├── main.tf
│       └── terraform.tfvars
└── modules/
    ├── networking/      # VPC, Public/Private Subnets, NAT Gateway, Security Groups
    ├── compute/         # ECS Cluster, Fargate Task Definition, ALB, Target Groups
    ├── storage/         # S3 Bucket, DynamoDB Tables with TTL, KMS Keys
    ├── auth/            # Cognito User Pool, App Client, Resource Server
    ├── cache/           # ElastiCache Redis Subnet Group & Cluster
    └── iam/             # Task Execution Role vs. Task Role (Least Privilege)
```

### 3.2 Key Cloud Architecture Principles to Implement
- **Zero Hardcoded Secrets**: Wire AWS SSM Parameter Store or AWS Secrets Manager into the ECS Task Definition using `secrets` syntax.
- **Private Subnets**: Keep ECS tasks and Redis in private subnets; only the Application Load Balancer resides in public subnets.
- **DynamoDB On-Demand (PAY_PER_REQUEST)**: Eliminates idle capacity costs for student/demo accounts.
- **S3 Lifecycle Rules**: Automatically transition uploaded files older than 30 days to S3 Standard-IA or Glacier.

---

## Phase 4: Event-Driven Serverless Integration (S3 → Lambda)

Connect containerized microservices (ECS) with serverless event processing (AWS Lambda).

### 4.1 Architecture Flow
1. Client requests S3 Presigned URL from FastAPI backend.
2. Client uploads high-resolution image directly to `s3://bucket/uploads/{user_id}/{file_id}.png`.
3. **S3 Event Notification** fires an `ObjectCreated` event to an **AWS Lambda function** (Python + Pillow).
4. **Lambda Function**:
   - Resizes image into a low-bandwidth thumbnail (e.g. 200x200).
   - Writes thumbnail to `s3://bucket/thumbnails/{file_id}.png`.
   - Updates the message entry in DynamoDB with `thumbnail_url`.
5. Lambda publishes a message to Redis Pub/Sub notifying the client that thumbnail processing is complete.

---

## Phase 5: Observability, Monitoring & Distributed Tracing

Production cloud engineering requires deep visibility into errors, latency, and resource health.

### 5.1 Structured Logging
- Replace all raw `print(...)` statements with `structlog` or Python `logging` emitting JSON formatted logs:
  ```json
  {"timestamp": "2026-11-27T12:00:00Z", "level": "info", "event": "message_sent", "chat_id": "...", "sender_id": "...", "duration_ms": 12.4}
  ```

### 5.2 Metrics & CloudWatch Dashboard
- **WebSocket Connection Gauges**: Track active open connections count in real time.
- **Latency Tracking**: Time spent reading/writing to DynamoDB vs publishing to Redis.
- **CloudWatch Alarms**:
  - Alert when ECS Task Memory Utilization exceeds 80%.
  - Alert on ALB 5XX error rate spikes.

### 5.3 Distributed Tracing (AWS X-Ray or OpenTelemetry)
- Trace an incoming WebSocket payload across the FastAPI handler → DynamoDB put → Redis publish to visualize exact latency bottlenecks.

---

## Phase 6: Testing & Production CI/CD Pipeline

A repository without tests looks like a hobby project; a repository with automated tests and CI/CD looks like an enterprise codebase.

### 6.1 Automated Test Suite (`pytest`)
- **Unit Tests**:
  - Test `FactoryHandler` for parsing chat, file requests, and errors.
  - Test auth token expiration and signature validation with mock JWTs.
- **Integration Tests**:
  - Use `pytest-asyncio` with `httpx` to test FastAPI endpoints.
  - Test WebSocket connection flow, message echo, and disconnect handling using FastAPI's `TestClient` / `TestClient.websocket_connect`.
  - Use `moto` or LocalStack to test DynamoDB and S3 interactions in memory without internet access.

### 6.2 GitHub Actions Workflows (`.github/workflows/`)
1. **`ci.yml` (Pull Request Validation)**:
   - Run `ruff` (linter) and `mypy` (static type checking).
   - Run `pytest` with test coverage reports (aim for >80% coverage).
   - Run `tflint` / `tfsec` security scans on Terraform code.
2. **`cd.yml` (Continuous Deployment on merge to `main`)**:
   - Build multi-arch Docker image with Docker Buildx.
   - Run vulnerability scanning on the Docker image (using Trivy).
   - Push image to Amazon ECR.
   - Trigger ECS Fargate rolling deployment (`aws ecs update-service --force-new-deployment`).

---

## Resume Portfolio Guide & Interview Preparation

### How to Highlight This on Your Resume

#### Headline Format:
> **Cloud-Native Real-Time Chat Platform** | *Python, FastAPI, AWS (ECS Fargate, DynamoDB, S3, Cognito), Redis, Terraform, Docker*

#### High-Impact Bullet Points (STAR / XYZ format):
* **Architecture & Scalability**: Architected a horizontally scalable real-time messaging application using FastAPI WebSockets on **AWS ECS Fargate**, achieving cross-container message routing via **Redis Pub/Sub** on AWS ElastiCache.
* **Infrastructure as Code (IaC)**: Automated deployment of 8+ AWS cloud resources (VPC, ALB, ECS, DynamoDB, Cognito, IAM roles) using modular **Terraform**, reducing environment provisioning time from hours to single-command automation.
* **Storage & Offloading**: Designed secure media transfer leveraging **Amazon S3 Presigned URLs**, offloading file payload bandwidth from application containers and enforcing client-side validation.
* **Event-Driven Serverless**: Engineered an asynchronous event-driven media pipeline using **S3 Event Notifications** and **AWS Lambda** to process and compress user media uploads with automated DynamoDB updates.
* **DevOps & Testing**: Built an automated **GitHub Actions CI/CD** pipeline with Docker container scanning, static type verification, and end-to-end WebSocket integration tests achieving 85%+ coverage.

---

### Key Technical Interview Questions to Prepare For

1. **"Why did you use Redis Pub/Sub instead of just handling everything inside FastAPI memory?"**
   * *Answer*: In a production containerized environment (like ECS Fargate), tasks scale horizontally across multiple instances. If Alice is connected to Container 1 and Bob is connected to Container 2, Container 1 has no direct memory access or socket handle to Bob. Redis acts as a centralized pub/sub backplane so any container can route messages to the appropriate client regardless of which container holds their socket.

2. **"Why S3 Presigned URLs instead of uploading files through the FastAPI server?"**
   * *Answer*: Streaming multi-megabyte file uploads through FastAPI ties up web server worker threads, consumes container memory, and limits concurrent WebSocket capacity. Presigned URLs grant secure, time-limited direct upload authorization to S3, completely bypassing the compute tier.

3. **"How does the database handle high-concurrency chat history queries?"**
   * *Answer*: Amazon DynamoDB uses a composite primary key (`chat_id` as Partition Key, `timestamp` as Sort Key). Querying recent history for a chat is an efficient single partition query with `ScanIndexForward=False` and `Limit=20`, avoiding full table scans and guaranteeing single-digit millisecond latency at scale.
