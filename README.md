# SnapShare

SnapShare is a local serverless image upload service. You upload a JPEG, PNG, or WEBP image, the backend validates the file and generates a thumbnail (max 300×300), stores both images in a private S3 bucket, and returns temporary presigned URLs to view them.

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
- Returns 1-hour presigned URLs for both the original and the thumbnail
- Simple web interface with drag-and-drop, file picker, upload progress bar, and side-by-side previews
- Runs locally with Docker and LocalStack, and uses the same SAM template for real AWS

## Prerequisites

- **Docker Desktop** running on your machine

No AWS account or LocalStack token is required to run locally.

## Run Locally

From the project folder, run:

```bash
docker compose up --build
```

Docker Compose will automatically start LocalStack, build and deploy the SAM stack (S3, Lambda, API Gateway), and start the frontend.

Wait until the terminal prints:

```text
SNAPSHARE READY
```

## Local URLs

- **Frontend:** http://localhost:8080
- **API base URL:** http://localhost:4566/_aws/execute-api/4mz50vnpvq/prod
- **Upload endpoint:** http://localhost:4566/_aws/execute-api/4mz50vnpvq/prod/upload
- **LocalStack health:** http://localhost:4566/_localstack/health

Open **http://localhost:8080** in your browser (use `localhost`, not `127.0.0.1`).

If you run a full reset (`docker compose down -v`) and start again, LocalStack generates a new API ID and bucket name. The updated URLs are printed in the terminal and served automatically at http://localhost:8080/runtime/config.json.

*(Note: http://localhost:4566 by itself shows a blank page because it is only the backend API gateway.)*

## Stop the Project

```bash
docker compose down
```

To also remove LocalStack data and volumes for a clean reset:

```bash
docker compose down -v
```
