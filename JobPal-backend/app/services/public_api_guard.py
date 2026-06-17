"""Anti-crawler controls for the public jobs API."""
from __future__ import annotations

import hashlib
import re
from datetime import datetime, timedelta
from typing import Optional

import jwt
from fastapi import HTTPException, Request
from loguru import logger

from app.config import get_settings
from app.services.redis_store import redis_store

settings = get_settings()


class PublicApiLimitExceeded(Exception):
    def __init__(self, message: str, retry_after: int = 60) -> None:
        self.message = message
        self.retry_after = max(1, retry_after)
        super().__init__(message)


def get_client_ip(request: Request) -> str:
    forwarded = request.headers.get("x-forwarded-for")
    if forwarded:
        return forwarded.split(",")[0].strip() or "unknown"
    real_ip = request.headers.get("x-real-ip")
    if real_ip:
        return real_ip.strip()
    return request.client.host if request.client else "unknown"


def get_device_id(request: Request) -> Optional[str]:
    return request.headers.get("x-device-id") or request.cookies.get("jobpal_device_id")


def optional_user_id_from_request(request: Request) -> Optional[int]:
    authorization = request.headers.get("authorization", "")
    if not authorization.lower().startswith("bearer "):
        return None

    token = authorization.split(" ", 1)[1].strip()
    try:
        payload = jwt.decode(
            token,
            settings.secret_key or "your-secret-key-change-in-production",
            algorithms=["HS256"],
        )
    except (jwt.ExpiredSignatureError, jwt.InvalidTokenError):
        return None

    user_id = payload.get("user_id")
    try:
        return int(user_id) if user_id is not None else None
    except (TypeError, ValueError):
        return None


def _hash(value: str, length: int = 16) -> str:
    return hashlib.sha256(value.encode("utf-8")).hexdigest()[:length]


def _seconds_until_day_end() -> int:
    now = datetime.utcnow()
    tomorrow = (now + timedelta(days=1)).replace(hour=0, minute=0, second=0, microsecond=0)
    return max(60, int((tomorrow - now).total_seconds()))


def _is_suspicious_user_agent(user_agent: str) -> bool:
    ua = user_agent.lower().strip()
    if not ua:
        return True
    suspicious_terms = (
        "python",
        "scrapy",
        "curl",
        "wget",
        "httpclient",
        "okhttp",
        "go-http-client",
        "java/",
        "node-fetch",
        "axios",
        "headless",
        "bot",
        "crawler",
        "spider",
    )
    return any(term in ua for term in suspicious_terms)


class PublicJobsGuard:
    """Fixed-window request controls for public job data."""

    def check_request_rate(self, request: Request) -> None:
        if not settings.public_jobs_rate_limit_enabled:
            return

        path = request.url.path
        if not path.startswith("/api/public/jobs"):
            return

        ip = get_client_ip(request)
        device_id = get_device_id(request)
        ua = request.headers.get("user-agent", "")
        ua_hash = _hash(ua or "empty")
        action = self._action_for_request(request)

        keys = [
            redis_store.key("public_jobs", "ip", ip, "minute"),
            redis_store.key("public_jobs", "ip", ip, "hour"),
            redis_store.key("public_jobs", "ua", ua_hash, "minute"),
        ]
        limits = [
            self._limit_for_action(settings.public_jobs_ip_minute_limit, action, ua),
            self._limit_for_action(settings.public_jobs_ip_hour_limit, action, ua),
            settings.public_jobs_ua_minute_limit,
        ]
        ttls = [60, 3600, 60]

        if device_id:
            keys.append(redis_store.key("public_jobs", "device", _hash(device_id), "minute"))
            limits.append(settings.public_jobs_device_minute_limit)
            ttls.append(60)

        allowed, rejected_key, retry_after = redis_store.eval_rate_limit_script(keys, limits, ttls)
        if not allowed:
            logger.warning(
                "[PUBLIC_JOBS_GUARD] rate limit | ip={} | device={} | action={} | key={}",
                ip,
                device_id[:8] if device_id else "N/A",
                action,
                rejected_key,
            )
            raise PublicApiLimitExceeded("请求过于频繁，请稍后再试", retry_after)

    def enforce_unauth_list_page(self, request: Request, page: int) -> None:
        if optional_user_id_from_request(request) is not None:
            return
        if page <= settings.public_jobs_unauth_max_page:
            return
        raise HTTPException(
            status_code=401,
            detail=f"未登录用户最多浏览前 {settings.public_jobs_unauth_max_page} 页，请登录后继续查看",
        )

    def enforce_unauth_detail_limit(self, request: Request, job_id: int) -> None:
        if optional_user_id_from_request(request) is not None:
            return
        self._enforce_daily_unauth_counter(
            request=request,
            scope="detail",
            limit=settings.public_jobs_unauth_detail_daily_limit,
            message="未登录用户今日查看职位详情次数已达上限，请登录后继续查看",
            extra=str(job_id),
        )

    def enforce_unauth_apply_limit(self, request: Request, job_id: int) -> None:
        if optional_user_id_from_request(request) is not None:
            return
        self._enforce_daily_unauth_counter(
            request=request,
            scope="apply",
            limit=settings.public_jobs_unauth_apply_daily_limit,
            message="未登录用户今日打开投递链接次数已达上限，请登录后继续投递",
            extra=str(job_id),
        )

    def _enforce_daily_unauth_counter(
        self,
        request: Request,
        scope: str,
        limit: int,
        message: str,
        extra: str,
    ) -> None:
        if limit <= 0:
            raise HTTPException(status_code=401, detail=message)

        identity = self._anonymous_identity(request)
        key = redis_store.key("public_jobs", "unauth", scope, identity, datetime.utcnow().strftime("%Y%m%d"))
        count = redis_store.incr_with_ttl(key, _seconds_until_day_end())
        if count > limit:
            logger.warning(
                "[PUBLIC_JOBS_GUARD] unauth {} limit | identity={} | count={} | extra={}",
                scope,
                identity,
                count,
                extra,
            )
            raise HTTPException(status_code=401, detail=message)

    def _anonymous_identity(self, request: Request) -> str:
        device_id = get_device_id(request)
        if device_id:
            return f"device:{_hash(device_id)}"
        ip = get_client_ip(request)
        ua = request.headers.get("user-agent", "")
        return f"ipua:{_hash(ip + '|' + ua)}"

    def _action_for_request(self, request: Request) -> str:
        path = request.url.path
        if request.method == "POST" and path.endswith("/apply-click"):
            return "apply"
        if re.search(r"/api/public/jobs/\d+$", path):
            return "detail"
        if path.endswith("/suggest"):
            return "suggest"
        if path.endswith("/auth/send-code"):
            return "auth_sms"
        return "list"

    def _limit_for_action(self, base_limit: int, action: str, user_agent: str) -> int:
        multiplier = {
            "suggest": 0.5,
            "list": 1.0,
            "detail": 1.5,
            "apply": 0.5,
            "auth_sms": 0.5,
        }.get(action, 1.0)
        limit = max(1, int(base_limit * multiplier))
        if _is_suspicious_user_agent(user_agent):
            limit = max(3, int(limit * 0.25))
        return limit


public_jobs_guard = PublicJobsGuard()
