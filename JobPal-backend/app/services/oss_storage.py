"""
Minimal Alibaba Cloud OSS client for private resume objects.

Uses OSS signature v1 over REST so the backend does not need an extra SDK
dependency. It supports the operations JobPal needs for resume storage:
upload, signed download URLs, and deletion.
"""
from __future__ import annotations

import base64
import hashlib
import hmac
import time
from dataclasses import dataclass
from email.utils import formatdate
from pathlib import Path
from typing import Optional
from urllib.parse import quote, urlencode, urlparse

import requests


class OSSConfigError(RuntimeError):
    """Raised when OSS is not configured for file operations."""


class OSSStorageError(RuntimeError):
    """Raised when an OSS operation fails."""


@dataclass(frozen=True)
class LocalObjectStorage:
    """Filesystem-backed object storage for local development and smoke tests."""

    root_dir: str

    def __post_init__(self) -> None:
        if not self.root_dir:
            raise OSSConfigError("本地简历存储目录未配置")
        Path(self.root_dir).mkdir(parents=True, exist_ok=True)

    def _path_for_key(self, object_key: str) -> Path:
        root = Path(self.root_dir).resolve()
        target = (root / object_key).resolve()
        if root not in target.parents and target != root:
            raise OSSStorageError("本地存储路径非法")
        return target

    def upload_bytes(self, object_key: str, data: bytes, content_type: str) -> None:
        del content_type
        target = self._path_for_key(object_key)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)

    def local_file_path(self, object_key: str) -> Path:
        target = self._path_for_key(object_key)
        if not target.is_file():
            raise OSSStorageError("本地简历文件不存在")
        return target

    def download_bytes(self, object_key: str) -> bytes:
        return self.local_file_path(object_key).read_bytes()

    def delete_object(self, object_key: str) -> None:
        target = self._path_for_key(object_key)
        if target.exists():
            target.unlink()


@dataclass(frozen=True)
class OSSObjectStorage:
    access_key_id: str
    access_key_secret: str
    bucket: str
    endpoint: str
    public_bucket_domain: str = ""
    region: str = ""
    timeout_seconds: int = 30

    def __post_init__(self) -> None:
        if not self.access_key_id or not self.access_key_secret:
            raise OSSConfigError("OSS AccessKey 未配置")
        if not self.bucket:
            raise OSSConfigError("OSS Bucket 未配置")
        if not self.endpoint:
            raise OSSConfigError("OSS Endpoint 未配置")

    @property
    def endpoint_url(self) -> str:
        endpoint = self.endpoint.strip()
        if not endpoint.startswith(("http://", "https://")):
            endpoint = f"https://{endpoint}"
        return endpoint.rstrip("/")

    @property
    def endpoint_host(self) -> str:
        return urlparse(self.endpoint_url).netloc

    @property
    def bucket_host(self) -> str:
        if self.public_bucket_domain:
            return self.public_bucket_domain.replace("https://", "").replace("http://", "").strip("/")
        return f"{self.bucket}.{self.endpoint_host}"

    def _sign(self, string_to_sign: str) -> str:
        digest = hmac.new(
            self.access_key_secret.encode("utf-8"),
            string_to_sign.encode("utf-8"),
            hashlib.sha1,
        ).digest()
        return base64.b64encode(digest).decode("utf-8")

    def _canonical_resource(self, object_key: str, params: Optional[dict[str, str]] = None) -> str:
        resource = f"/{self.bucket}/{object_key}"
        if not params:
            return resource
        signed_keys = {
            "acl",
            "uploads",
            "location",
            "cors",
            "logging",
            "website",
            "referer",
            "lifecycle",
            "delete",
            "append",
            "tagging",
            "objectMeta",
            "uploadId",
            "partNumber",
            "security-token",
            "position",
            "response-cache-control",
            "response-content-disposition",
            "response-content-encoding",
            "response-content-language",
            "response-content-type",
            "response-expires",
        }
        canonical_params = []
        for key in sorted(params):
            if key not in signed_keys:
                continue
            value = params[key]
            canonical_params.append(key if value == "" else f"{key}={value}")
        if canonical_params:
            resource = f"{resource}?{'&'.join(canonical_params)}"
        return resource

    def _canonical_oss_headers(self, headers: dict[str, str]) -> str:
        oss_headers = []
        for key, value in headers.items():
            lower_key = key.lower()
            if not lower_key.startswith("x-oss-"):
                continue
            clean_value = " ".join(str(value).strip().split())
            oss_headers.append((lower_key, clean_value))
        if not oss_headers:
            return ""
        return "".join(f"{key}:{value}\n" for key, value in sorted(oss_headers))

    def _object_url(self, object_key: str) -> str:
        return f"https://{self.bucket_host}/{quote(object_key, safe='/')}"

    def upload_bytes(self, object_key: str, data: bytes, content_type: str) -> None:
        content_md5 = base64.b64encode(hashlib.md5(data).digest()).decode("utf-8")
        request_date = formatdate(timeval=None, localtime=False, usegmt=True)
        canonical_resource = self._canonical_resource(object_key)
        headers = {
            "Content-MD5": content_md5,
            "Content-Type": content_type,
            "Date": request_date,
            "x-oss-server-side-encryption": "AES256",
        }
        canonical_headers = self._canonical_oss_headers(headers)
        string_to_sign = "\n".join(["PUT", content_md5, content_type, request_date, f"{canonical_headers}{canonical_resource}"])
        authorization = f"OSS {self.access_key_id}:{self._sign(string_to_sign)}"

        response = requests.put(
            self._object_url(object_key),
            data=data,
            headers={**headers, "Authorization": authorization},
            timeout=self.timeout_seconds,
        )
        if response.status_code not in (200, 201):
            raise OSSStorageError(f"OSS 上传失败: {response.status_code} {response.text[:200]}")

    def signed_download_url(
        self,
        object_key: str,
        expires_seconds: int = 900,
        filename: Optional[str] = None,
        content_type: Optional[str] = None,
    ) -> str:
        expires_at = int(time.time()) + max(60, expires_seconds)
        params = {
            "OSSAccessKeyId": self.access_key_id,
            "Expires": str(expires_at),
        }
        if filename:
            safe_filename = filename.replace('"', "")
            params["response-content-disposition"] = f'attachment; filename="{safe_filename}"'
        if content_type:
            params["response-content-type"] = content_type

        canonical_resource = self._canonical_resource(object_key, params)
        string_to_sign = "\n".join(["GET", "", "", str(expires_at), canonical_resource])
        params["Signature"] = self._sign(string_to_sign)
        return f"{self._object_url(object_key)}?{urlencode(params)}"

    def download_bytes(self, object_key: str) -> bytes:
        response = requests.get(
            self.signed_download_url(object_key, expires_seconds=300),
            timeout=self.timeout_seconds,
        )
        if response.status_code != 200:
            raise OSSStorageError(f"OSS 下载失败: {response.status_code} {response.text[:200]}")
        return response.content

    def delete_object(self, object_key: str) -> None:
        request_date = formatdate(timeval=None, localtime=False, usegmt=True)
        canonical_resource = self._canonical_resource(object_key)
        string_to_sign = "\n".join(["DELETE", "", "", request_date, canonical_resource])
        authorization = f"OSS {self.access_key_id}:{self._sign(string_to_sign)}"

        response = requests.delete(
            self._object_url(object_key),
            headers={"Authorization": authorization, "Date": request_date},
            timeout=self.timeout_seconds,
        )
        if response.status_code not in (200, 202, 204, 404):
            raise OSSStorageError(f"OSS 删除失败: {response.status_code} {response.text[:200]}")
