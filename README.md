# SnapShare

SnapShare is a serverless image upload service built for local execution and AWS deployment. Upload a JPEG, PNG, or WEBP image, and the backend validates the file, generates a thumbnail (max 300×300), stores both in a private S3 bucket, and returns temporary 1-hour presigned URLs to view them.

## Tech Stack

- Python 3.12 (AWS Lambda)
- AWS SAM (CloudFormation infrastructure)
- Amazon API Gateway
- Amazon S3 (private, encrypted bucket)
- Pillow and Boto3
- Docker, Docker Compose, and LocalStack
- HTML, CSS, JavaScript, and Nginx (frontend)

## Main Features

- Upload JPEG, PNG, and WEBP images up to 4 MB
- Validates actual image bytes, format, dimensions, and file size
- Generates an aspect-ratio-preserving thumbnail (max 300×300)
- Stores originals and thumbnails in a private S3 bucket with AES256 encryption
- Returns 1-hour presigned URLs for both images
- Simple web UI with drag-and-drop, file picker, progress bar, and side-by-side previews
- Uses the same `template.yaml` SAM template for local LocalStack runs and real AWS deployment

## Prerequisites

- **Docker Desktop** running on your machine

No AWS account or LocalStack token is required for local startup.

## Run Locally

From the project folder, run:

```bash
docker compose up --build
```

Docker Compose starts LocalStack, builds and deploys `template.yaml` (S3, Lambda, API Gateway), and launches the frontend automatically.

Wait until the terminal prints `SNAPSHARE READY`.

## URLs

- **Frontend:** http://localhost:8080 (use `localhost`, not `127.0.0.1`)
- **API & Upload endpoint:** generated dynamically on startup and printed in the terminal:
  - API base URL: `http://localhost:4566/_aws/execute-api/<API_ID>/prod`
  - Upload endpoint: `http://localhost:4566/_aws/execute-api/<API_ID>/prod/upload`
- **LocalStack health:** http://localhost:4566/_localstack/health

The frontend automatically reads the active API URL and bucket name from http://localhost:8080/runtime/config.json.

*(Note: http://localhost:4566 alone shows a blank page because it is LocalStack's backend API gateway, not a web UI.)*

## Stop the Project

```bash
docker compose down
```

To remove LocalStack data and volumes for a full reset (the next start generates a new API ID and bucket name):

```bash
docker compose down -v
```

If `docker compose down` prints `Network snapshare-net Resource is still in use`, LocalStack left a sibling Lambda container running on `snapshare-net`. Remove it and the network with:

```bash
docker rm -f $(docker ps -aq --filter "name=snapshare-localstack-lambda-")
docker network rm snapshare-net
```

## AWS Deployment

The same `template.yaml` is intended for real AWS deployment using `sam build --use-container` and `sam deploy --guided`. When the optional local endpoint parameters are left empty (their defaults), Lambda connects directly to Amazon S3 over HTTPS using its IAM execution role.
