#!/bin/sh
set -eu

CONFIG_FILE="/usr/share/nginx/runtime/config.json"
INTERNAL_LOCALSTACK="${LOCALSTACK_INTERNAL_URL:-http://localstack:4566}"
FRONTEND_URL="${FRONTEND_PUBLIC_URL:-http://localhost:8080}"

read_json_string() {
  key="$1"
  sed -n "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" "${CONFIG_FILE}" | head -n 1
}

if [ ! -f "${CONFIG_FILE}" ]; then
  echo "[frontend] ERROR: Missing runtime config at ${CONFIG_FILE}. Deployer did not complete successfully." >&2
  exit 1
fi

API_ID="$(read_json_string "apiId")"
API_BASE_URL="$(read_json_string "apiBaseUrl")"
UPLOAD_URL="$(read_json_string "apiUrl")"
BUCKET_NAME="$(read_json_string "bucketName")"
STAGE="$(read_json_string "stage")"
LOCALSTACK_URL="$(read_json_string "localstackUrl")"
LOCALSTACK_HEALTH_URL="$(read_json_string "localstackHealthUrl")"

if [ -z "${API_ID}" ] || [ -z "${API_BASE_URL}" ] || [ -z "${UPLOAD_URL}" ] || [ -z "${BUCKET_NAME}" ]; then
  echo "[frontend] ERROR: Incomplete runtime config in ${CONFIG_FILE}." >&2
  exit 1
fi

nginx -g "daemon off;" &
NGINX_PID=$!

cleanup() {
  kill -TERM "${NGINX_PID}" 2>/dev/null || true
  wait "${NGINX_PID}" 2>/dev/null || true
}
trap cleanup TERM INT

wait_for_http_200() {
  url="$1"
  label="$2"
  i=0
  code="000"
  while [ "${i}" -lt 20 ]; do
    code="$(curl -s -o /dev/null -w "%{http_code}" "${url}" || echo "000")"
    if [ "${code}" = "200" ]; then
      return 0
    fi
    i=$((i + 1))
    sleep 1
  done
  echo "[frontend] ERROR: ${label} check failed at ${url} (last HTTP status: ${code})." >&2
  return 1
}

check_localstack_services() {
  health_json="$(curl -sf "${INTERNAL_LOCALSTACK%/}/_localstack/health" || echo "")"
  for svc in s3 lambda apigateway cloudformation; do
    if ! printf '%s' "${health_json}" | grep -Eq "\"${svc}\":[[:space:]]*\"(available|running)\""; then
      echo "[frontend] ERROR: LocalStack service '${svc}' is not ready." >&2
      return 1
    fi
  done
  return 0
}

INTERNAL_UPLOAD_URL="${INTERNAL_LOCALSTACK%/}/_aws/execute-api/${API_ID}/${STAGE:-prod}/upload"

if ! wait_for_http_200 "http://127.0.0.1:8080/healthz" "Frontend health"; then
  cleanup
  exit 1
fi

if ! wait_for_http_200 "http://127.0.0.1:8080/runtime/config.json" "Frontend runtime config"; then
  cleanup
  exit 1
fi

if ! wait_for_http_200 "${INTERNAL_LOCALSTACK%/}/_localstack/health" "LocalStack health"; then
  cleanup
  exit 1
fi

if ! check_localstack_services; then
  cleanup
  exit 1
fi

API_STATUS="000"
i=0
while [ "${i}" -lt 15 ]; do
  API_STATUS="$(curl -s -o /dev/null -w "%{http_code}" -X OPTIONS \
    -H "Origin: ${FRONTEND_URL}" \
    -H "Access-Control-Request-Method: POST" \
    -H "Access-Control-Request-Headers: content-type" \
    "${INTERNAL_UPLOAD_URL}" || echo "000")"
  if [ "${API_STATUS}" = "200" ] || [ "${API_STATUS}" = "204" ]; then
    break
  fi
  i=$((i + 1))
  sleep 1
done

if [ "${API_STATUS}" != "200" ] && [ "${API_STATUS}" != "204" ]; then
  echo "[frontend] ERROR: Upload API preflight failed at ${INTERNAL_UPLOAD_URL} (last HTTP status: ${API_STATUS})." >&2
  cleanup
  exit 1
fi

cat <<EOF

==========================================================
SNAPSHARE READY

Frontend:          ${FRONTEND_URL} [healthy]
API:               ${API_BASE_URL}
Upload endpoint:   ${UPLOAD_URL} [healthy]
LocalStack:        ${LOCALSTACK_URL} [s3, lambda, apigateway, cloudformation: healthy]
LocalStack health: ${LOCALSTACK_HEALTH_URL}
S3 bucket:         ${BUCKET_NAME} [private, AES256]
==========================================================

EOF

wait "${NGINX_PID}"
