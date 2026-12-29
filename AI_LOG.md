# AI usage log

AI tools were used as development assistance during SnapShare. The developer remains responsible for reviewing, understanding and testing the final code.

This log records real assistance and corrections from the development conversation. Add Antigravity's actual prompts and changes after its implementation is reviewed. Do not invent prompts, errors or test results.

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

The initial plan included moving code into separate service modules. Given the time available, the decision was to avoid a broad refactor and focus on getting the current upload flow working first.

**Correction:** Keep the existing handler structure unless a specific change is needed for correctness or testing.

## Antigravity assistance

Complete this section after reviewing Antigravity's actual work:

- Actual tasks delegated:
- Files created or changed:
- Important suggestions accepted:
- Suggestions rejected or modified:
- Tests Antigravity actually ran:
- Manual checks performed by the developer:

## Developer verification

Do not mark a feature as verified just because an AI tool generated code for it. Record the actual command, test, response or browser check used to verify it.
