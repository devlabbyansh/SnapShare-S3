FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    SAM_CLI_TELEMETRY=0

RUN apt-get update \
    && apt-get install -y --no-install-recommends curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --upgrade pip \
    && pip install awscli awscli-local aws-sam-cli aws-sam-cli-local

WORKDIR /app

COPY template.yaml ./template.yaml
COPY src/ ./src/
COPY scripts/deploy-local.sh ./scripts/deploy-local.sh

RUN sed -i 's/\r$//' ./scripts/deploy-local.sh \
    && chmod +x ./scripts/deploy-local.sh

ENTRYPOINT ["/app/scripts/deploy-local.sh"]
