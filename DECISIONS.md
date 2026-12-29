# Design decisions

This file records the main choices made for SnapShare and why they were selected. Update it if the final implementation differs.

## 1. AWS Lambda for image processing

**Chosen:** Python AWS Lambda.

**Why:** The challenge asks for a small serverless image-upload service. Lambda runs the upload and thumbnail logic without managing a long-running application server.

**Alternative considered:** A continuously running API server in a container.

**Why not chosen:** It would add server management that is not needed for this workload.

## 2. API Gateway as the HTTP entry point

**Chosen:** API Gateway connected to the Lambda function.

**Why:** It provides an HTTP endpoint for the frontend and multipart upload requests while keeping the processing code in Lambda.

**Alternative considered:** Exposing a separate FastAPI server.

**Why not chosen:** It would add another backend layer and is not required for the challenge.

## 3. S3 for object storage

**Chosen:** Amazon S3.

**Why:** S3 is designed for object storage and works with standard Boto3 calls. The original image and thumbnail can be stored as separate objects.

**Security decision:** The bucket should block public access. Objects are accessed through temporary presigned URLs rather than public-read permissions.

## 4. Pillow for image processing

**Chosen:** Pillow.

**Why:** It supports the required image formats and provides image validation and thumbnail generation in Python.

**Current intended limits:** JPEG, PNG and WEBP, with size and dimension limits enforced by the application. Confirm the final values against the implementation.

## 5. Presigned URLs

**Chosen:** S3 presigned GET URLs.

**Why:** They allow temporary access to private objects without opening the bucket to the public.

**Trade-off:** Anyone who receives a valid URL can use it until it expires. The expiry period should be short enough for the demo's needs.

## 6. AWS SAM for infrastructure as code

**Chosen:** AWS SAM.

**Why:** SAM is designed for serverless applications and can define the Lambda function, API event and related AWS resources in one template.

**Alternative considered:** Terraform or CDK.

**Why not chosen:** SAM keeps this small Lambda/API project focused and uses a template that is straightforward to explain.

## 7. LocalStack and Docker for local development

**Chosen:** LocalStack with Docker-based local services.

**Why:** The challenge asks for local development without requiring an AWS account or credit card. Docker provides a repeatable local environment, while LocalStack emulates the AWS services used by the application.

**Limitation:** An emulator is not identical to AWS. IAM enforcement, networking, service behaviour and presigned URL hostnames can differ. Real-AWS readiness still needs review.

## 8. Synchronous thumbnail generation

**Chosen:** Generate the thumbnail during the upload request.

**Why:** It keeps the flow easy to follow: receive, validate, generate, store, return links.

**Alternative considered:** S3 event notifications and a second asynchronous Lambda.

**Why not chosen:** That design adds resources and operational steps that are unnecessary for this challenge's small scope.

## 9. Assumptions to confirm

- The multipart form field is named `image`.
- Supported formats are JPEG, PNG and WEBP.
- The original and thumbnail are stored under separate object-key prefixes.
- Presigned URLs expire after the configured interval.
- The local environment uses LocalStack; real deployment uses AWS endpoints and credentials/roles.
- The final frontend and endpoint paths must match the verified implementation.

## 10. Changes from this draft

After implementation is complete, record any differences between these decisions and the final code. Do not leave a decision here if the project does not actually implement it.