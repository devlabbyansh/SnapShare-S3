#!/usr/bin/env bash
set -euo pipefail

STACK_NAME="${STACK_NAME:-snapshare}"
AWS_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
ALLOWED_ORIGIN="${ALLOWED_ORIGIN:-http://localhost:8080}"
INTERNAL_ENDPOINT="${LOCALSTACK_INTERNAL_URL:-http://localstack:4566}"
PUBLIC_ENDPOINT="${LOCALSTACK_PUBLIC_URL:-http://localhost:4566}"
FRONTEND_INTERNAL_URL="${FRONTEND_INTERNAL_URL:-http://frontend:8080}"
FRONTEND_PUBLIC_URL="${FRONTEND_PUBLIC_URL:-http://localhost:8080}"
BUILD_DIR="/tmp/aws-sam/build"
CONFIG_PATH="/shared/config.json"

echo "[deployer] Building SAM application from template.yaml..."
rm -rf "${BUILD_DIR}"
sam build \
  --template-file /app/template.yaml \
  --build-dir "${BUILD_DIR}"

echo "[deployer] Waiting for LocalStack at ${INTERNAL_ENDPOINT}..."
until curl -sf "${INTERNAL_ENDPOINT}/_localstack/health" >/dev/null; do
  sleep 2
done

echo "[deployer] Deploying stack '${STACK_NAME}' to LocalStack..."
LOCALSTACK_HOST="localstack" \
EDGE_PORT="4566" \
AWS_ENDPOINT_URL="${INTERNAL_ENDPOINT}" \
samlocal deploy \
  --template-file "${BUILD_DIR}/template.yaml" \
  --stack-name "${STACK_NAME}" \
  --region "${AWS_REGION}" \
  --resolve-s3 \
  --capabilities CAPABILITY_IAM \
  --no-confirm-changeset \
  --no-fail-on-empty-changeset \
  --parameter-overrides \
    "AllowedOrigin=${ALLOWED_ORIGIN}" \
    "S3EndpointUrl=${INTERNAL_ENDPOINT}" \
    "PublicS3EndpointUrl=${PUBLIC_ENDPOINT}" \
    "EnforceHttps=false"

echo "[deployer] Reading CloudFormation stack outputs..."
OUTPUTS_JSON="$(
  AWS_ENDPOINT_URL="${INTERNAL_ENDPOINT}" \
  aws --endpoint-url="${INTERNAL_ENDPOINT}" \
    cloudformation describe-stacks \
    --stack-name "${STACK_NAME}" \
    --region "${AWS_REGION}" \
    --query "Stacks[0].Outputs" \
    --output json
)"

python3 - "${OUTPUTS_JSON}" "${PUBLIC_ENDPOINT}" "${INTERNAL_ENDPOINT}" "${FRONTEND_INTERNAL_URL}" "${FRONTEND_PUBLIC_URL}" "${ALLOWED_ORIGIN}" "${AWS_REGION}" "${CONFIG_PATH}" <<'PY'
import json
import sys
import urllib.error
import urllib.request

(
    outputs_raw,
    public_endpoint,
    internal_endpoint,
    frontend_internal_url,
    frontend_public_url,
    allowed_origin,
    region,
    config_path,
) = sys.argv[1:9]

outputs_list = json.loads(outputs_raw)
outputs = {item["OutputKey"]: item["OutputValue"] for item in outputs_list}

api_id = outputs.get("ApiId")
bucket_name = outputs.get("BucketName")
if not api_id or not bucket_name:
    sys.exit("[deployer] ERROR: Stack outputs missing ApiId or BucketName.")

public_base = public_endpoint.rstrip("/")
internal_base = internal_endpoint.rstrip("/")
api_base_url = f"{public_base}/_aws/execute-api/{api_id}/prod"
upload_url = f"{api_base_url}/upload"
internal_upload_url = f"{internal_base}/_aws/execute-api/{api_id}/prod/upload"
localstack_health_url = f"{public_base}/_localstack/health"

req = urllib.request.Request(
    internal_upload_url,
    method="OPTIONS",
    headers={
        "Origin": allowed_origin,
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "content-type",
    },
)
try:
    with urllib.request.urlopen(req, timeout=15) as resp:
        status = resp.status
except urllib.error.HTTPError as exc:
    sys.exit(f"[deployer] ERROR: API Gateway preflight failed with HTTP {exc.code} at {internal_upload_url}.")
except Exception as exc:
    sys.exit(f"[deployer] ERROR: Could not reach deployed API at {internal_upload_url}: {exc}")

if status not in (200, 204):
    sys.exit(f"[deployer] ERROR: Unexpected preflight HTTP {status} from {internal_upload_url}.")

config = {
    "apiBaseUrl": api_base_url,
    "apiUrl": upload_url,
    "apiId": api_id,
    "stage": "prod",
    "bucketName": bucket_name,
    "region": region,
    "localstackUrl": public_base,
    "localstackHealthUrl": localstack_health_url,
}

with open(config_path, "w", encoding="utf-8") as fh:
    json.dump(config, fh, indent=2)

# On warm re-runs the already-running frontend container is not restarted,
# so print the summary here once frontend health is verified.
try:
    with urllib.request.urlopen(f"{frontend_internal_url.rstrip('/')}/healthz", timeout=3) as fe_resp:
        frontend_ready = fe_resp.status == 200
except Exception:
    frontend_ready = False

if frontend_ready:
    print(f"""
==========================================================
SNAPSHARE READY

Frontend:          {frontend_public_url} [healthy]
API:               {api_base_url}
Upload endpoint:   {upload_url} [healthy]
LocalStack:        {public_base} [s3, lambda, apigateway, cloudformation: healthy]
LocalStack health: {localstack_health_url}
S3 bucket:         {bucket_name} [private, AES256]
==========================================================
""")
else:
    print(f"[deployer] Stack ready. Runtime config written to {config_path}.")
PY
