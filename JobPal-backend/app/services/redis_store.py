"""Small Redis wrapper used by request risk controls.

Production uses Redis for cross-process counters. Local/test environments can
run without Redis; the in-memory fallback keeps behavior deterministic while
preserving the same API surface.
"""
from __future__ import annotations

import time
from threading import Lock
from typing import Optional

from loguru import logger

from app.config import get_settings


class RedisStore:
    """Best-effort Redis client with an in-memory fallback."""

    def __init__(self) -> None:
        self.settings = get_settings()
        self._client = None
        self._memory: dict[str, tuple[int, float]] = {}
        self._lock = Lock()
        self._connect_attempted = False

    @property
    def available(self) -> bool:
        return self.client is not None

    @property
    def client(self):
        if self._connect_attempted:
            return self._client

        self._connect_attempted = True
        if not self.settings.redis_url:
            return None

        try:
            import redis

            self._client = redis.Redis.from_url(
                self.settings.redis_url,
                socket_timeout=self.settings.redis_socket_timeout_seconds,
                socket_connect_timeout=self.settings.redis_socket_timeout_seconds,
                decode_responses=True,
            )
            self._client.ping()
            logger.info("[REDIS] connected for risk controls")
        except Exception as exc:
            logger.warning("[REDIS] unavailable, using in-memory fallback: {}", exc)
            self._client = None

        return self._client

    def key(self, *parts: object) -> str:
        clean_parts = [str(part).replace(" ", "_") for part in parts if part is not None and str(part) != ""]
        return ":".join([self.settings.redis_key_prefix, *clean_parts])

    def incr_with_ttl(self, key: str, ttl_seconds: int) -> int:
        client = self.client
        if client:
            try:
                value = int(client.incr(key))
                if value == 1:
                    client.expire(key, ttl_seconds)
                return value
            except Exception as exc:
                logger.warning("[REDIS] incr failed, falling back to memory: {}", exc)
                self._client = None

        return self._memory_incr(key, ttl_seconds)

    def ttl(self, key: str) -> int:
        client = self.client
        if client:
            try:
                return int(client.ttl(key))
            except Exception as exc:
                logger.warning("[REDIS] ttl failed, falling back to memory: {}", exc)
                self._client = None

        with self._lock:
            item = self._memory.get(key)
            if not item:
                return -2
            _, expires_at = item
            left = int(expires_at - time.time())
            return max(left, -2)

    def set_nx_ex(self, key: str, ttl_seconds: int) -> bool:
        client = self.client
        if client:
            try:
                return bool(client.set(key, "1", nx=True, ex=ttl_seconds))
            except Exception as exc:
                logger.warning("[REDIS] set nx failed, falling back to memory: {}", exc)
                self._client = None

        with self._lock:
            self._cleanup_expired_locked()
            if key in self._memory:
                return False
            self._memory[key] = (1, time.time() + ttl_seconds)
            return True

    def eval_rate_limit_script(self, keys: list[str], limits: list[int], ttls: list[int]) -> tuple[bool, str, int]:
        """Atomically check and increment fixed-window counters.

        Returns (allowed, rejected_key, retry_after_seconds).
        """
        if len(keys) != len(limits) or len(keys) != len(ttls):
            raise ValueError("keys, limits and ttls must have the same length")

        client = self.client
        if client:
            script = """
            for i, key in ipairs(KEYS) do
              local current = tonumber(redis.call('GET', key) or '0')
              local limit = tonumber(ARGV[i])
              if current >= limit then
                local ttl = redis.call('TTL', key)
                if ttl < 0 then ttl = tonumber(ARGV[#KEYS + i]) end
                return {0, key, ttl}
              end
            end
            for i, key in ipairs(KEYS) do
              local value = redis.call('INCR', key)
              if value == 1 then
                redis.call('EXPIRE', key, tonumber(ARGV[#KEYS + i]))
              end
            end
            return {1, '', 0}
            """
            try:
                result = client.eval(script, len(keys), *keys, *limits, *ttls)
                return bool(int(result[0])), str(result[1] or ""), int(result[2] or 0)
            except Exception as exc:
                logger.warning("[REDIS] eval failed, falling back to memory: {}", exc)
                self._client = None

        return self._memory_rate_limit(keys, limits, ttls)

    def clear_prefix(self, prefix: str) -> int:
        """Testing/admin helper for clearing a prefix."""
        client = self.client
        full_prefix = self.key(prefix)
        if client:
            cursor = 0
            deleted = 0
            while True:
                cursor, keys = client.scan(cursor=cursor, match=f"{full_prefix}*", count=100)
                if keys:
                    deleted += int(client.delete(*keys))
                if cursor == 0:
                    return deleted

        with self._lock:
            keys = [key for key in self._memory if key.startswith(full_prefix)]
            for key in keys:
                del self._memory[key]
            return len(keys)

    def _memory_incr(self, key: str, ttl_seconds: int) -> int:
        with self._lock:
            self._cleanup_expired_locked()
            now = time.time()
            value, expires_at = self._memory.get(key, (0, now + ttl_seconds))
            if expires_at <= now:
                value = 0
                expires_at = now + ttl_seconds
            value += 1
            self._memory[key] = (value, expires_at)
            return value

    def _memory_rate_limit(self, keys: list[str], limits: list[int], ttls: list[int]) -> tuple[bool, str, int]:
        with self._lock:
            self._cleanup_expired_locked()
            now = time.time()
            for key, limit, ttl in zip(keys, limits, ttls):
                value, expires_at = self._memory.get(key, (0, now + ttl))
                if value >= limit:
                    return False, key, max(1, int(expires_at - now))

            for key, ttl in zip(keys, ttls):
                value, expires_at = self._memory.get(key, (0, now + ttl))
                if expires_at <= now:
                    value = 0
                    expires_at = now + ttl
                self._memory[key] = (value + 1, expires_at)

            return True, "", 0

    def _cleanup_expired_locked(self) -> None:
        now = time.time()
        expired = [key for key, (_, expires_at) in self._memory.items() if expires_at <= now]
        for key in expired:
            del self._memory[key]


redis_store = RedisStore()
