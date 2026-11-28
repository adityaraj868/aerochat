# Aerochat deployment log

## Goal and constraints

- Prepare the cloned project for a small AWS demonstration through November 30, 2026.
- Credit balance reported by the user: USD 82.26 on November 27.
- Region shown in the user's console: Mumbai (`ap-south-1`).
- Calculate the chosen configuration's cost before provisioning. Prior budget figures are targets, not quotes.
- Keep credentials and secrets out of Git, screenshots, and this log.
- Record each completed step, its verification, and any blockers here.
- Plan resource cleanup after the final demo; no deletion is scheduled or performed yet.

## Step 1 — Repository and machine inspection (November 27)

Completed:

- Confirmed working directory: `/Users/sparshkhandelwal/Desktop/aerochat`.
- Confirmed origin: `https://github.com/adityaraj868/aerochat.git`.
- Homebrew Git reported a clean working tree on `main`, tracking `origin/main`, before this log was added. Remote freshness has not been checked.
- Located working Git at `/opt/homebrew/bin/git` (2.48.1).
- Located working AWS CLI at `/opt/homebrew/bin/aws` (2.36.29).
- Found local Python 3.14; the application Dockerfile specifies Python 3.11.
- Docker Desktop was not found at `/Applications/Docker.app`; no Docker command was found on the current PATH.
- No `.env` file or infrastructure provisioning definitions were found in the inspected project.
- Reviewed application code, configuration, Dockerfile, build specification, and README.

Blockers:

- Apple's default Git and Homebrew operations report an unaccepted Xcode license.
- The assistant workspace does not permit writes inside `.git`. Creating `chore/deployment-setup` failed; the branch does not yet exist.
- AWS CLI credentials/account access have not been verified. No AWS resources have been created.

## Step 2 — Create an isolated branch (completed)

Run from Terminal:

```sh
cd /Users/sparshkhandelwal/Desktop/aerochat
/opt/homebrew/bin/git switch -c chore/deployment-setup
/opt/homebrew/bin/git status --short --branch
```

Expected: branch `chore/deployment-setup`, with this log shown as an untracked file. Creating the branch preserves this file.

For subsequent commands, make Homebrew tools discoverable in that terminal session:

```sh
export PATH="/opt/homebrew/bin:$PATH"
```

If installing dependencies through Homebrew, first review and accept the Xcode license yourself:

```sh
sudo xcodebuild -license
```

The assistant has not accepted the license. Do not share passwords or AWS secret keys in chat.

## Remaining steps

### 3. Prepare and verify local runtime

- Use Python 3.11 to match the container, or install Docker Desktop and use its Python 3.11 environment.
- Install pinned dependencies in an isolated environment; verify installation and startup.
- Add a documented `.env.example` containing placeholders only.
- Add a tracked `.dockerignore` so secrets, Git metadata, and virtual environments are not copied into images. The current `.gitignore` excludes `.dockerignore`; adjust that rule.
- Set up local Redis using a valid URL such as `redis://localhost:6379`.

### 4. Fix application issues before public deployment

Findings from static inspection; runtime verification remains pending:

- Redis's default configuration lacks a URL scheme.
- Session cookie settings need explicit local HTTP versus deployed HTTPS configuration.
- Validate Cognito access-token claims appropriately, including token use and app client identity.
- Enforce chat membership for history reads and message/file actions.
- Return usable download URLs for attachments loaded from message history.
- Handle offline recipients and malformed/unknown messages without disrupting connections.
- Review session expiration, error propagation, and AWS client startup/shutdown.
- Add focused tests for authentication, chat authorization, and the fixed message/file paths.

### 5. Connect AWS application services

- Verify the intended AWS account and region without exposing credentials.
- Inspect existing resources before creating duplicates.
- Configure least-privilege access for development and ECS roles.
- Provision/configure Cognito, S3 with appropriate CORS, and four DynamoDB tables:
  - `WebSocketUsers`: partition key `user_id` (String).
  - `UserSessions`: partition key `session_id` (String); TTL attribute `ttl`.
  - `ChatSessions`: partition key `chat_id` (String).
  - `ChatMessages`: partition key `chat_id` (String), sort key `timestamp` (String).
- Configure local Cognito callback `/authorize` and required environment variables.
- Test two-user login, new chats, live messages, offline history, attachments, and logout locally.

### 6. Deploy a small AWS demo

- Estimate Mumbai costs for the exact task, load balancer, cache, IPv4, and storage choices.
- Select a network design that avoids unnecessary NAT Gateway costs.
- Build and push the application image to ECR.
- Configure ECS Fargate, roles, secrets/configuration, logging, and `/health` checks.
- Configure ALB, HTTPS hostname/certificate, and deployed Cognito callback URLs.
- Select and test an affordable shared Redis-compatible cache configuration.
- Verify one task first; test two tasks for cross-container messaging.
- Complete the build/deploy workflow: current `buildspec.yml` only builds and pushes an image.

### 7. Verify and record results

- Record deployed URL, non-secret resource names, chosen sizes, and cost estimate.
- Verify login, authorization, messaging across tasks, uploads, downloads after reload, and reconnect behavior.
- Record test commands and actual outcomes; do not mark unrun checks as passed.
- Commit changes on the deployment branch and push when Git access is available; do not merge into main without review.

### 8. Cleanup after the final demonstration

- Confirm the demo is complete and preserve any wanted data before deletion.
- Remove project-specific ECS services/tasks, ALB/listeners/target groups, cache, and unnecessary networking resources.
- Review remaining ECR images, S3 data, DynamoDB tables, logs, DNS, and other resources for retention or deletion.
- Check billing afterward; stopping containers alone does not remove all charges.

## Current verification status

- Source inspection: completed.
- Branch creation: completed by user; verified `chore/deployment-setup` using Git.
- Runtime, dependency installation, tests, and Docker build: not run.
- AWS identity/resource inspection and deployment: not run.
- Local configuration changes: completed as recorded below.

## Step 3 progress — Local configuration preparation (November 27)

- Verified current branch is `chore/deployment-setup`.
- Added `.env.example` with placeholders and Mumbai region; real AWS values remain pending.
- Corrected default Redis URL to `redis://localhost:6379`.
- Added `COOKIE_SECURE` configuration, defaulting to true; local example sets false for HTTP. Both session cookies use this setting.
- Changed login-session cookie SameSite to Lax for the standard redirect login flow.
- Added `.dockerignore` to exclude secrets, local environments, and Git metadata; removed its exclusion from `.gitignore`.
- Validation: all Python files passed AST syntax parsing; `git diff --check` passed. Dependencies and live login remain untested.
- Homebrew package operations still fail due to unaccepted Xcode license. Python 3.11 and Redis installation are pending.

Next user terminal actions (system-level setup outside assistant writable paths):

```sh
sudo xcodebuild -license
/opt/homebrew/bin/brew install python@3.11 redis
```

Review the license and accept it yourself if you agree. Once installation finishes, the assistant can create the project virtual environment and continue dependency setup.

## Step 3 continuation — Automated local setup

- User requested that setup commands be handled by the assistant wherever permitted.
- Created `.venv` with the existing Python 3.14 installation, avoiding a system-level Homebrew installation. Docker remains on Python 3.11; compatibility must be verified separately.
- Started installing the unchanged pinned requirements into `.venv`; package downloads are reachable. Completion is pending.
- Created an ignored `.env` with a randomly generated session secret and owner-only file permissions. AWS resource values remain empty.
- Checked local port 6379: no Redis server is listening.
- AWS STS identity check returned NoCredentials; no AWS account connection or resources were created.
- Homebrew/license instructions above are now optional alternatives, not prerequisites for this attempted local setup.

### Automated setup verified after reconnection

- All 55 pinned dependencies installed in `.venv` using Python 3.14.
- `pip check` passed: no broken requirements.
- Application import succeeded (15 routes).
- In-process ASGI checks passed: `/health` returns 200 and expected JSON; unauthenticated `/api/me` returns 401. These checks do not run AWS/Redis startup or prove end-to-end readiness.
- Branch remains `chore/deployment-setup`; local changes are not committed.
- Started AWS CLI browser-based remote login; authentication outcome pending.
- AWS resource configuration and local Redis remain pending.

- AWS CLI still reported `NoCredentials`. Started a same-device browser login with a temporary, isolated `aerochat-demo` profile so the browser can return authorization directly to the CLI. Sign-in and read-only resource inventory are pending. No cloud resources were changed.

- Created a dedicated local AWS CLI profile, `aerochat-demo`, in the isolated temporary CLI configuration and verified its region is `ap-south-1`. The existing `revaudit-deploy` profile was left untouched. The new profile has no authenticated AWS identity yet; no IAM or cloud resources were changed.

- Paused personal-account IAM setup while evaluating the course's AWS Academy sandbox. No IAM identity was created. Before choosing the sandbox, verify course authorization, allowed services and regions, and whether the login and hosted demo can run through the presentation. Keep lab credentials out of chat and the repository.

- AWS Academy sandbox read-only check: the browser terminal used the `runserver` role. Cognito `ListUserPools`, DynamoDB `ListTables`, and S3 `ListAllMyBuckets` returned `AccessDenied`. ECS `ListClusters` was typed, with no result shown. The earlier Academy AWS Console screenshot displayed a different account from the terminal error, so terminal denials do not establish the console session's permissions. Next check: open Cognito User pools in the Academy console in `us-east-1` without creating a resource.

- Switched the deployment target back to the user's personal AWS account in Mumbai after the Academy browser terminal denied the initial inventory calls. Academy Console permissions remain unverified. Keep the dedicated `aerochat-demo` CLI profile and use a project IAM identity. Personal-account resource inventory and deployment are still pending.

- Confirmed from the AWS Console that `aerochat-deploy` was created in the personal AWS account with console access enabled and a 12-hour sign-in duration. First sign-in, CLI authentication, and project permissions are pending.

- User confirmed first console sign-in as `aerochat-deploy`. Started a fresh same-device CLI sign-in for `aerochat-demo` in Mumbai. The CLI could not open Chrome automatically, so the AWS authorization link was provided for the user's existing Incognito session. CLI identity verification is pending.

- After the user completed the browser authorization step, the `aerochat-demo` STS check returned `NoCredentials`. The CLI login process reported that the environment's network policy blocked the AWS sign-in endpoint. Browser approval therefore did not establish a usable CLI session. No AWS resource inventory was run and no resources were provisioned in this step.

- Fixed FastAPI shutdown so AWS client context managers release their connections and the Redis listener is cancelled and awaited. Verified that the app starts, serves `/health`, and shuts down locally with no AWS API requests, and that DynamoDB is cleaned up if S3 initialization fails. Redis and Cognito are still unconfigured for end-to-end tests. The session has no AWS connector, and live deployment remains blocked by the CLI network policy.

- November 28: The Chrome extension exposed the signed-in `aerochat-deploy` console. Verified in Mumbai that DynamoDB rejects `dynamodb:ListTables`. Prepared `deploy/aws-inventory-policy.json` for an administrator to review. It grants regional list access for Cognito, DynamoDB, and ECS, and account-wide listing of S3 bucket names. It grants no data or resource changes. The policy has not been applied.

- With user approval, created and verified the `AerochatInventoryReadOnly` inline policy on `aerochat-deploy`. DynamoDB inventory succeeded in Mumbai and explicitly reported no tables. The S3 general-purpose inventory showed two buckets across the account. The ECS Mumbai screen showed zero clusters. Cognito displayed its getting-started page, so the user-pool count remains unverified. No hosting or application resources were created.

- Prepared `deploy/application-services.json` for the Mumbai demo. It defines the four expected on-demand DynamoDB tables, a private attachment bucket, and an invitation-only Cognito Lite pool with a localhost callback. The browser is on the CloudFormation upload screen. Template upload and stack creation have not occurred.
- Corrected Cognito access-token verification to require the expected issuer, expiration, token use, and app client. A local signed Cognito-style access-token check passed. Live Cognito sign-in remains untested.

- November 28: With user approval, uploaded the application-services template using AWS Template Studio and created the `aerochat-demo` stack in Mumbai. AWS reported `CREATE_COMPLETE` for the stack and all eight resources. The four DynamoDB tables, private attachment bucket, Cognito user pool, client, and domain are live. The initial callback and S3 origin are localhost. Configured the non-secret resource identifiers in the ignored local environment file.
- Template Studio used a separate CloudFormation template storage bucket. Include its Aerochat template object in cleanup, and delete the bucket only if it is empty and no other stacks or templates rely on it.
- Cognito app-client secret, test users, app runtime authorization, Redis, hosting, and end-to-end tests are pending. No hosting resources were launched in this phase.

- November 28 hosting prep: enforced chat membership before reading history or sending WebSocket messages, scoped file confirmations to the sender's upload prefix, restored signed attachment links in history, escaped chat content in the browser, and handled offline recipients without attempting Redis when it is unavailable. Local HTTP checks passed for chat membership and attachment history.
- Generated and imported the build template from `deploy/build-image-template.py`. It packages nine allowlisted app files, sets up a private ECR repository and a CodeBuild project, and scopes its service role to uploading the app image and writing build logs. CloudFormation is on the final review screen for `aerochat-demo-build`. No build role, build job, or hosting service has been launched in this phase.

- November 28: Created the approved `aerochat-demo-build` stack in Mumbai. CloudFormation reported all four resources complete: ECR repository, log group, CodeBuild role, and CodeBuild project. The approved `Start build` request was rejected before a job started because the account has a zero-build queue limit. CloudShell also declined to create an environment, reporting that AWS account verification is in progress. No usable Docker executable was found locally. No image was built or pushed, and hosting was not started.

- November 28: Retried the existing CodeBuild project in Mumbai. AWS rejected it again with the zero-build queue error. Service Quotas showed a current Linux/Small allowance of 0 and an AWS default of 1. Submitted a request for a total quota of one concurrent Linux/Small build and verified the request appears as Pending. No build, image push, or hosting launch occurred during the retry.

- November 28, 08:31 IST: With user approval, submitted the `aerochat-demo-ec2-builder` stack in Mumbai to bypass the CodeBuild queue. AWS accepted it and started provisioning. The temporary builder has no inbound access and is configured to terminate after the build or the shutdown timer. ECR publication remains to be verified.

- Verified `Builder` reached `CREATE_COMPLETE` at 08:33:58 IST and the EC2 console showed instance `i-020391ef36630e243` running with 3/3 health checks. ECR was still empty at the latest check and the completion log had not appeared in S3. Image build and push are unverified. No ECS hosting was launched.

- November 28: The user chose direct EC2 hosting. Added `deploy/aws-direct-ec2-host.json` and `deploy/ec2-host-bootstrap.sh`. The template uses one stoppable Mumbai `t3.small`, encrypted gp3 storage, a reserved public IPv4 address, a project-scoped IAM role and a renewable Let's Encrypt HTTPS certificate. It uses the existing Cognito, DynamoDB and private S3 resources. It does not use CodeBuild or ECR at runtime.
- CloudFormation validated and imported the template and is on the final review screen for `aerochat-demo-host`. The public instance and IAM role have not been created. After launch, update the application stack's `AppOrigin` to the HTTPS address and verify `/health` and the Cognito login redirect before sharing the link.

- November 28, 08:45 IST: Submitted the approved `aerochat-demo-host` stack. AWS reserved `65.1.51.172`. At 08:46 IST, submitted the `aerochat-demo` update to set `AppOrigin` to `https://65.1.51.172`. The change preview showed in-place modifications to the S3 bucket CORS configuration and Cognito app client. Host bootstrap and public HTTPS verification are pending.

- November 28: Verified `aerochat-demo` reached `UPDATE_COMPLETE` at 08:47 IST and `aerochat-demo-host` completed with EC2 instance `i-0c1cad483a2701ff3` and Elastic IP `65.1.51.172` in Mumbai. Verified `https://65.1.51.172/health` returns `{"status":"ok"}` over trusted HTTPS. The root URL opened the Cognito email/password sign-in page with the callback `https://65.1.51.172/authorize`. Account sign-in, chat messaging, and file uploads were not exercised. The instance was left running. Stop/start preserves the URL while the Elastic IP is retained. The disk and Elastic IP remain billable while stopped.

- November 28: User confirmed two Cognito accounts can sign in to the public EC2 site. A screenshot of the chat page shows `hi` sent and received between the two accounts with the WebSocket status Online. This verifies the core two-person chat flow in the browser. File uploads were not tested in this session.

- November 28: User reported that file upload also works in the deployed two-account chat. This is a user-reported result; I did not independently inspect the uploaded object or download link in this step.
