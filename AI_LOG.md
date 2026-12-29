# AI usage log

AI tools were used as development assistance during SnapShare. The developer remains responsible for reviewing, understanding and testing the final code.

This log records actual assistance and corrections from development. No prompts, errors or test results are fabricated.

## Assistance used

- Discussed the challenge requirements and selected a simple serverless architecture using Python Lambda, API Gateway, S3, SAM and a local AWS emulator.
- Worked through multipart request parsing and Base64 decoding for image uploads.
- Added image validation using Pillow, including format, file-size and dimension checks.
- Worked through thumbnail generation and storing original and thumbnail objects in S3.
- Added presigned URL generation so private S3 objects can be accessed temporarily.
- Configured API Gateway binary media handling for multipart uploads.
- Discussed S3 failure handling and cleanup of a partially uploaded original object.
- Installed and checked AWS SAM CLI and Docker locally.

## Examples of AI-assisted corrections

### 1. Incorrect Boto3 operation name

An AI-provided code suggestion used `get_objetc` instead of `get_object` when generating the original image's presigned URL.

**Correction:** The operation name was corrected to `get_object`. This matters because Boto3 needs the exact S3 operation name.

### 2. Trusting the uploaded Content-Type

The initial implementation used the MIME type supplied in the multipart request when storing the image in S3.

**Correction:** The implementation was changed to derive the MIME type from the image format detected by Pillow. A client-provided Content-Type can be incorrect or spoofed.

### 3. Scope and structure

The initial plan included moving code into separate service modules. Given the time available, the decision was to avoid a broad refactor and keep the existing single handler file.

**Correction:** Kept the logic inside `src/handlers/upload.py` with small helper functions rather than adding a separate services layer.

## Antigravity assistance

- **Actual tasks delegated:** Audited the starter repo, fixed bugs and security issues in `src/handlers/upload.py` and `template.yaml`, set up Docker Compose + LocalStack + SAM deployer + Nginx frontend, added and ran automated tests, audited dependencies, inspected `https://github.com/Somil011/SnapShare` for LocalStack dashboard comparison, simplified the folder structure, updated documentation, and pushed to GitHub.
- **Files created or changed:**
  - Modified: `src/handlers/upload.py`, `template.yaml`, `Dockerfile`, `docker-compose.yml`, `.gitignore`, `README.md`, `AI_LOG.md`, `COST.md`, `DECISIONS.md`
  - Created: `src/__init__.py`, `src/handlers/__init__.py`, `src/requirements.txt`, `scripts/deploy-local.sh`, `docker/nginx.conf`, `docker/frontend-entrypoint.sh`, `frontend/index.html`, `frontend/style.css`, `frontend/app.js`, `.dockerignore`, `.gitattributes`
  - Removed during final cleanup: empty `src/services/`, duplicate root `requirements.txt`, `requirements-dev.txt`, `tests/` (after running and recording results), `.pytest_cache/`, `__pycache__/`, and most of `.venv/` (`Scripts/python.exe` remained locked by the IDE's Python language server and is gitignored).
- **Important suggestions accepted:**
  - Moved Lambda runtime dependencies into `src/requirements.txt` because `sam build` reads `<CodeUri>/requirements.txt` (`src/`).
  - Upgraded `Pillow` from `11.3.0` to `13.0.0` after checking 2025/2026 CVEs affecting versions `< 13.0.0`.
  - Split `S3_ENDPOINT_URL` (internal Docker URL) and `PUBLIC_S3_ENDPOINT_URL` (browser-reachable presigned URL host) while omitting both on real AWS via CloudFormation conditions.
  - Replaced `S3CrudPolicy` with least-privilege `s3:PutObject`, `s3:GetObject`, and `s3:DeleteObject` scoped to `${SnapShareBucket.Arn}/*`.
  - Pinned `localstack/localstack:4.14.0` (runs locally without a mandatory auth token) and added `EXTRA_CORS_ALLOWED_ORIGINS=https://app.localstack.cloud` plus optional `LOCALSTACK_AUTH_TOKEN`.
  - Added `/healthz` with `access_log off` and printed `SNAPSHARE READY` at the bottom on both cold starts and warm re-runs.
  - Switched from deprecated `/restapis/<id>/prod/_user_request_` to `/_aws/execute-api/<id>/prod`.
- **Suggestions rejected or corrected:**
  - First draft mounted `shared_config` inside read-only `/usr/share/nginx/html/runtime:ro`, which failed in Docker with `read-only file system`. Fixed by mounting at `/usr/share/nginx/runtime:ro` with an Nginx `alias`.
  - First draft of `requirements-dev.txt` omitted `PyYAML`, failing in the clean `.venv` until added.
  - First integration test asserted HTTP `403` on unsigned S3 `GET` against LocalStack Community `4.14.0`, which returned `200`. Updated to verify `PublicAccessBlockConfiguration`, encryption, and ownership via S3 API, keeping strict `403` gated behind `SNAPSHARE_STRICT_IAM=1` for real AWS.
  - `docker/nginx.conf` initially used SPA fallback `try_files $uri $uri/ /index.html;`, returning `200` for `/nginx.conf`. Changed to `=404`.
  - First `sam validate` call omitted `--region us-east-1`, failing without a local AWS profile. Fixed by passing `--region us-east-1`.
  - Did not copy the reference repo's Terraform or session-cookie architecture; kept AWS SAM + presigned URLs.
- **Tests Antigravity actually ran:**
  - `sam validate --region us-east-1 --template-file A:\snapshare\template.yaml` — valid SAM template.
  - `pytest tests -v` (before `tests/` removal, with `SNAPSHARE_RUN_INTEGRATION=1` and `Pillow==13.0.0`): **42 passed in 55.93s** (29 unit, 5 SAM/security, 8 live integration).
  - Live HTTP + S3 verification after cold boot (`docker compose down -v; docker compose up --build -d`): JPEG, PNG, and WEBP uploads returned `200`, `originals/` and `thumbnails/` verified in S3 with expected dimensions (`300×225`, `300×150`), presigned downloads returned `200` with exact original bytes and `X-Amz-Expires=3600`, invalid/empty/oversized/missing-field requests returned `400`/`413`.
  - Live LocalStack `awslocal s3api` checks confirmed all 4 `PublicAccessBlockConfiguration` flags `true`, `AES256`, and `BucketOwnerEnforced`.
  - Dashboard CORS `OPTIONS` checks with `Origin: https://app.localstack.cloud` returned `Access-Control-Allow-Origin: https://app.localstack.cloud` (`204`/`200`).
  - Final teardown check (`docker compose down`): exited `0`, printed `Network snapshare-net Resource is still in use`. Investigation via `docker ps -a` found one orphaned sibling Lambda container (`snapshare-localstack-lambda-snapshare-upload-92ab9091a57b0e55dea9d4e891f4837f`, `Up About an hour`, spawned by LocalStack via `/var/run/docker.sock` outside Compose). Removing that container allowed `docker network rm snapshare-net` to succeed cleanly.
  - Secret scan across repo files returned `0` hits before pushing.
- **Not tested automatically:**
  - Interactive browser UI click-through via Chrome DevTools (remote debugging was unavailable).
  - Interactive login to `https://app.localstack.cloud` (requires the developer's account).
  - Real AWS deployment (no AWS CLI/credentials configured on this machine).
- **Manual checks performed by the developer:**
  - Ran `docker compose up --build` locally and opened `http://localhost:8080` in Chrome.
  - Flagged that the `SNAPSHARE READY` banner was scrolled off by healthcheck logs (fixed with `/healthz` and warm-run banner output).
  - Reviewed `README.md`, `COST.md`, `DECISIONS.md`, and `AI_LOG.md`.

## Developer verification

Do not mark a feature as verified just because an AI tool generated code for it. Record the actual command, test, response or browser check used to verify it.
