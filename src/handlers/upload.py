import base64
import binascii
import io
import json
import logging
import os
import uuid
import warnings
from email import policy
from email.parser import BytesParser

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError
from PIL import Image, ImageOps, UnidentifiedImageError

logger = logging.getLogger(__name__)
logger.setLevel(logging.INFO)


def _create_s3_client(endpoint_url=None):
    region_name = os.environ.get("AWS_REGION", "us-east-1")
    if endpoint_url:
        # Path-style addressing avoids *.localhost DNS failures on local emulators.
        return boto3.client(
            "s3",
            region_name=region_name,
            endpoint_url=endpoint_url,
            config=Config(signature_version="s3v4", s3={"addressing_style": "path"}),
        )
    return boto3.client(
        "s3",
        region_name=region_name,
        config=Config(signature_version="s3v4"),
    )


S3_ENDPOINT_URL = os.environ.get("S3_ENDPOINT_URL") or None
PUBLIC_S3_ENDPOINT_URL = os.environ.get("PUBLIC_S3_ENDPOINT_URL") or None

s3 = _create_s3_client(S3_ENDPOINT_URL)
_s3_presign = (
    _create_s3_client(PUBLIC_S3_ENDPOINT_URL)
    if PUBLIC_S3_ENDPOINT_URL and PUBLIC_S3_ENDPOINT_URL != S3_ENDPOINT_URL
    else None
)

MAX_IMAGE_SIZE = 4 * 1024 * 1024
# Headroom for multipart boundaries/headers before parsing into memory.
MAX_REQUEST_SIZE = MAX_IMAGE_SIZE + 512 * 1024
MAX_IMAGE_WIDTH = 4096
MAX_IMAGE_HEIGHT = 4096
MAX_IMAGE_PIXELS = 16_000_000
ALLOWED_FORMATS = {"JPEG", "PNG", "WEBP"}
MIME_TYPES = {
    "JPEG": "image/jpeg",
    "PNG": "image/png",
    "WEBP": "image/webp",
}
THUMBNAIL_SIZE = (300, 300)
PRESIGNED_URL_EXPIRES_IN = 3600
IMAGE_ERRORS = (
    UnidentifiedImageError,
    OSError,
    SyntaxError,
    ValueError,
    Image.DecompressionBombError,
    Image.DecompressionBombWarning,
)

Image.MAX_IMAGE_PIXELS = MAX_IMAGE_PIXELS


def _get_presign_client():
    return _s3_presign if _s3_presign is not None else s3


def _response(status_code, payload):
    allowed_origin = os.environ.get("ALLOWED_ORIGIN", "http://localhost:8080")
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": allowed_origin,
            "Access-Control-Allow-Methods": "POST,OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type",
            "X-Content-Type-Options": "nosniff",
        },
        "body": json.dumps(payload),
    }


def _error(status_code, message):
    return _response(status_code, {"error": message})


def _extract_boundary(content_type):
    for part in content_type.split(";")[1:]:
        param = part.strip()
        if param.lower().startswith("boundary="):
            value = param.split("=", 1)[1].strip().strip('"')
            return value or None
    return None


def _decode_body(body, is_encoded):
    if is_encoded:
        return base64.b64decode(body, validate=True)
    if isinstance(body, bytes):
        return body
    try:
        return body.encode("latin-1")
    except UnicodeEncodeError:
        return body.encode("utf-8")


def _parse_image_upload(event):
    """Extract (image_bytes, filename) from a multipart API Gateway event."""
    raw_headers = event.get("headers") or {}
    headers = {
        str(key).lower(): str(value)
        for key, value in raw_headers.items()
        if value is not None
    }
    content_type = headers.get("content-type", "")
    body = event.get("body", "")
    is_encoded = bool(event.get("isBase64Encoded", False))

    if not body:
        return None, _error(400, "Request body is empty.")
    if "\r" in content_type or "\n" in content_type:
        return None, _error(400, "Invalid Content-Type header.")
    if not content_type.lower().startswith("multipart/form-data"):
        return None, _error(400, "Content-Type must be multipart/form-data.")
    if not _extract_boundary(content_type):
        return None, _error(400, "Multipart boundary is missing.")

    if is_encoded and isinstance(body, str) and len(body) > (MAX_REQUEST_SIZE * 4 // 3) + 4:
        return None, _error(413, "Request size exceeds the allowed limit.")

    try:
        body_bytes = _decode_body(body, is_encoded)
    except (ValueError, binascii.Error):
        return None, _error(400, "Invalid Base64 request body.")

    if len(body_bytes) > MAX_REQUEST_SIZE:
        return None, _error(413, "Request size exceeds the allowed limit.")

    message_headers = f"Content-Type: {content_type}\r\nMIME-Version: 1.0\r\n\r\n".encode("utf-8")
    try:
        message = BytesParser(policy=policy.default).parsebytes(message_headers + body_bytes)
    except Exception:
        return None, _error(400, "Invalid multipart request.")

    if not message.is_multipart():
        return None, _error(400, "Invalid multipart request.")

    image_data = None
    filename = None
    for part in message.iter_parts():
        if part.get_param("name", header="content-disposition") == "image":
            image_data = part.get_payload(decode=True)
            filename = part.get_filename()
            break

    if not image_data:
        return None, _error(400, "No image uploaded or image is empty.")
    if len(image_data) > MAX_IMAGE_SIZE:
        return None, _error(413, "Image size exceeds the 4 MB limit.")
    if not filename or not filename.strip():
        return None, _error(400, "filename is missing.")

    return image_data, None


def _validate_and_create_thumbnail(image_data):
    """Verify image safety/format and return (format, content_type, thumbnail_bytes)."""
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            with Image.open(io.BytesIO(image_data)) as img:
                width, height = img.size
                image_format = img.format
                img.verify()
    except IMAGE_ERRORS:
        return None, _error(400, "Invalid or unsafe image file.")

    if image_format not in ALLOWED_FORMATS:
        return None, _error(400, "Only JPEG, PNG and WEBP images are allowed.")

    if width > MAX_IMAGE_WIDTH or height > MAX_IMAGE_HEIGHT or width * height > MAX_IMAGE_PIXELS:
        return None, _error(400, "Image dimensions exceed the allowed limit.")

    # Re-open after verify() and call load() to catch truncated pixel streams.
    thumbnail_buffer = io.BytesIO()
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            with Image.open(io.BytesIO(image_data)) as img:
                img.load()
                img = ImageOps.exif_transpose(img)
                img.thumbnail(THUMBNAIL_SIZE)
                if image_format == "JPEG" and img.mode in ("RGBA", "LA", "P"):
                    img = img.convert("RGB")
                img.save(thumbnail_buffer, format=image_format)
    except IMAGE_ERRORS:
        return None, _error(400, "Invalid or corrupted image file.")

    # Derive Content-Type from Pillow's detected format rather than client headers.
    return (image_format, MIME_TYPES[image_format], thumbnail_buffer.getvalue()), None


def _cleanup_objects(bucket_name, keys):
    for key in keys:
        try:
            s3.delete_object(Bucket=bucket_name, Key=key)
        except (ClientError, BotoCoreError) as cleanup_error:
            logger.warning("Failed to clean up S3 object %s: %s", key, cleanup_error)


def handler(event, context):
    bucket_name = os.environ.get("BUCKET_NAME")
    if not bucket_name:
        logger.error("BUCKET_NAME environment variable is not set.")
        return _error(500, "Server storage configuration is missing.")

    image_data, error_response = _parse_image_upload(event or {})
    if error_response:
        return error_response

    processed, error_response = _validate_and_create_thumbnail(image_data)
    if error_response:
        return error_response

    image_format, image_content_type, thumbnail_data = processed
    image_id = str(uuid.uuid4())
    extension = image_format.lower()
    original_key = f"originals/{image_id}.{extension}"
    thumbnail_key = f"thumbnails/{image_id}_thumb.{extension}"

    try:
        s3.put_object(
            Bucket=bucket_name,
            Key=original_key,
            Body=image_data,
            ContentType=image_content_type,
        )
        s3.put_object(
            Bucket=bucket_name,
            Key=thumbnail_key,
            Body=thumbnail_data,
            ContentType=image_content_type,
        )
    except (ClientError, BotoCoreError) as error:
        _cleanup_objects(bucket_name, [original_key])
        logger.error("S3 upload failed: %s", error)
        return _error(500, "Image upload failed. Please try again.")

    presign_client = _get_presign_client()
    try:
        original_url = presign_client.generate_presigned_url(
            "get_object",
            Params={"Bucket": bucket_name, "Key": original_key},
            ExpiresIn=PRESIGNED_URL_EXPIRES_IN,
        )
        thumbnail_url = presign_client.generate_presigned_url(
            "get_object",
            Params={"Bucket": bucket_name, "Key": thumbnail_key},
            ExpiresIn=PRESIGNED_URL_EXPIRES_IN,
        )
    except (ClientError, BotoCoreError) as error:
        _cleanup_objects(bucket_name, [original_key, thumbnail_key])
        logger.error("Failed to generate presigned URLs: %s", error)
        return _error(500, "Image upload failed. Please try again.")

    return _response(
        200,
        {
            "message": "Image uploaded successfully",
            "original_url": original_url,
            "thumbnail_url": thumbnail_url,
            "expires_in": PRESIGNED_URL_EXPIRES_IN,
        },
    )
