# Design decisions

This file records the key architecture choices in the final SnapShare implementation and why they were selected.

## 1. AWS Lambda for image processing

**Chosen:** Python 3.12 AWS Lambda (`x86_64`, `512 MB`, `30s` timeout) in `src/handlers/upload.py`.

**Why:** Matches the serverless requirement and runs validation, thumbnailing, and S3 operations without managing a long-running application server. Keeping logic in one handler with small helpers keeps the project easy to follow.

**Alternative considered:** A continuously running FastAPI/Flask container or splitting into a separate services layer.

**Why not chosen:** Adds server management or unnecessary abstraction for a ~280-line handler.

## 2. API Gateway REST API as the HTTP entry point

**Chosen:** Explicit `AWS::Serverless::Api` (`SnapShareApi`, stage `prod`) with `BinaryMediaTypes: [multipart/form-data]`, CORS for a single configurable `AllowedOrigin` (default `http://localhost:8080`), and throttling (`10 req/s`, burst `20`).

**Why:** Provides reliable binary `multipart/form-data` pass-through to Lambda, explicit outputs (`ApiId`, `ApiEndpoint`, `UploadUrl`), and basic rate limiting across AWS and LocalStack.

**Alternative considered:** API Gateway HTTP API or a separate backend server.

**Why not chosen:** REST API has simpler `BinaryMediaTypes` configuration and better LocalStack parity for multipart uploads.

## 3. Private S3 bucket with encryption and least-privilege IAM

**Chosen:** Private S3 bucket with all four `PublicAccessBlockConfiguration` flags enabled, `ObjectOwnership: BucketOwnerEnforced` (ACLs disabled), SSE-S3 (`AES256`) default encryption, and a 7-day `AbortIncompleteMultipartUpload` lifecycle rule. A bucket policy denying non-HTTPS (`aws:SecureTransport: false`) requests is enabled by default (`EnforceHttps=true`) and set to `false` only for local HTTP LocalStack.

**IAM:** Lambda uses an inline policy granting only `s3:PutObject`, `s3:GetObject` (required because presigned URLs inherit the signer's permissions), and `s3:DeleteObject` (for rollback cleanup) scoped to `${SnapShareBucket.Arn}/*`.

**Trade-off:** Bucket `DeletionPolicy` uses default `Delete` for clean teardown; production deployments storing user data should enable `Retain` and consider versioning/object expiration.

## 4. Pillow 13.0.0 for validation and thumbnailing

**Chosen:** `Pillow==13.0.0` (installed via `src/requirements.txt`, which `sam build` reads from `CodeUri: src/`).

**Why:** Upgraded from `11.3.0` to clear multiple 2025/2026 CVEs fixed in `13.0.0`. The handler:
- Accepts only JPEG, PNG, and WEBP detected from actual bytes (ignoring client MIME type and extension).
- Enforces `4 MB` max image size (`4.5 MB` pre-parse body limit, fitting safely under Lambda's 6 MB synchronous payload limit when base64-encoded).
- Enforces `4096×4096` max dimensions and `16,000,000` max pixels with `DecompressionBombWarning` escalated to an error (so a `4096×4096` image of `16,777,216` pixels is rejected).
- Calls `img.load()` before resizing to catch truncated pixel streams, applies `exif_transpose`, converts incompatible JPEG modes (`RGBA`/`LA`/`P`) to `RGB`, and creates a max `300×300` thumbnail without copying EXIF metadata.

## 5. Presigned GET URLs and dual local endpoints

**Chosen:** Temporary S3 presigned `get_object` URLs expiring in `3600` seconds (1 hour) for `originals/<uuid>.<ext>` and `thumbnails/<uuid>_thumb.<ext>` (`.jpeg` for JPEG).

**Dual endpoints for LocalStack:** `template.yaml` defines optional `S3EndpointUrl` and `PublicS3EndpointUrl` parameters guarded by CloudFormation conditions (`AWS::NoValue` on real AWS). Locally, Lambda writes to `http://localstack:4566` inside Docker while signing presigned URLs against `http://localhost:4566` with path-style addressing so host browsers can open them with valid SigV4 signatures.

**Trade-off:** Anyone holding a valid presigned URL can access the object until it expires. For stricter per-user isolation, session-authenticated proxy downloads would be required.

## 6. AWS SAM for infrastructure as code

**Chosen:** AWS SAM (`template.yaml`).

**Why:** Purpose-built for serverless Lambda/API Gateway stacks and deploys identically to LocalStack (`samlocal deploy`) and real AWS (`sam build --use-container && sam deploy --guided`) without emulator-only code branches.

**Alternative considered:** Terraform or CDK. Not chosen to keep the stack simple and aligned with the existing starter template.

## 7. LocalStack 4.14.0, Docker Compose, and static Nginx frontend

**Chosen:** `docker-compose.yml` running:
- `localstack/localstack:4.14.0` (pinned so `docker compose up --build` works with zero mandatory auth token, while supporting optional `LOCALSTACK_AUTH_TOKEN` and `EXTRA_CORS_ALLOWED_ORIGINS=https://app.localstack.cloud` for the Web App dashboard).
- A one-shot `python:3.12-slim` `deployer` container that runs `sam build` (building Linux `cp312` wheels without Docker-in-Docker), deploys `template.yaml`, verifies API `OPTIONS`, and writes `/shared/config.json`.
- `nginx:1.27-alpine` serving the vanilla HTML/CSS/JS frontend on `http://localhost:8080` with `/healthz` (`access_log off`), CSP/security headers, `404` fallback, and a `SNAPSHARE READY` summary printed at the bottom on both cold starts and warm re-runs.

**API path:** Uses LocalStack's current `/_aws/execute-api/<api_id>/prod/upload` route instead of the deprecated `/_user_request_` path.

**Known emulator limitations:** LocalStack Community `4.14.0` does not enforce `PublicAccessBlockConfiguration` on unsigned HTTP `GET`s (returning `200` instead of `403`) and reports `retentionInDays: None` on log groups even though `RetentionInDays: 14` is declared in `template.yaml`. Because LocalStack spawns sibling Lambda containers on `snapshare-net` via `/var/run/docker.sock` outside Compose, an ungraceful stop or earlier run can leave an orphaned Lambda container causing `Network snapshare-net Resource is still in use` on `docker compose down` (remove it with `docker rm -f`).

## 8. Synchronous thumbnail generation

**Chosen:** Generate the thumbnail synchronously inside the `POST /upload` Lambda call.

**Why:** Keeps the upload flow straightforward (receive, validate, resize, store both, roll back on failure, return both URLs) with no extra queues or async polling.
