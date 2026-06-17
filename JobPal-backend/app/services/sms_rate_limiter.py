"""
SMS Rate Limiter - 短信验证码风控服务
多维度限频：手机号、IP、设备ID
"""
import time
from typing import Optional, Tuple
from collections import defaultdict
from threading import Lock
from loguru import logger

from app.services.redis_store import redis_store


class SmsRateLimiter:
    """
    短信验证码风控服务
    
    限制策略：
    - 手机号：60秒1次，每天5次
    - IP：1分钟5次，1小时20次
    - 设备ID：每天10次（防代理池核心）
    """
    
    # 限制配置
    PHONE_COOLDOWN = 60           # 手机号冷却时间（秒）
    PHONE_DAILY_LIMIT = 5         # 手机号每日上限
    IP_MINUTE_LIMIT = 5           # IP每分钟上限
    IP_HOUR_LIMIT = 20            # IP每小时上限
    DEVICE_DAILY_LIMIT = 10       # 设备每日上限
    
    def __init__(self):
        # 使用内存存储（单实例部署）
        # 格式: {key: [(timestamp, count), ...]}
        self._phone_records: dict[str, list[float]] = defaultdict(list)
        self._ip_records: dict[str, list[float]] = defaultdict(list)
        self._device_records: dict[str, list[float]] = defaultdict(list)
        self._blacklist_ip: set[str] = set()
        self._blacklist_device: set[str] = set()
        self._lock = Lock()
        
        # 清理计时器
        self._last_cleanup = time.time()
        self._cleanup_interval = 3600  # 每小时清理一次
    
    def _cleanup_old_records(self) -> None:
        """清理过期记录"""
        now = time.time()
        if now - self._last_cleanup < self._cleanup_interval:
            return
        
        self._last_cleanup = now
        day_ago = now - 86400
        hour_ago = now - 3600
        
        # 清理手机号记录（保留24小时内的）
        for phone in list(self._phone_records.keys()):
            self._phone_records[phone] = [
                ts for ts in self._phone_records[phone] if ts > day_ago
            ]
            if not self._phone_records[phone]:
                del self._phone_records[phone]
        
        # 清理IP记录（保留1小时内的）
        for ip in list(self._ip_records.keys()):
            self._ip_records[ip] = [
                ts for ts in self._ip_records[ip] if ts > hour_ago
            ]
            if not self._ip_records[ip]:
                del self._ip_records[ip]
        
        # 清理设备记录（保留24小时内的）
        for device in list(self._device_records.keys()):
            self._device_records[device] = [
                ts for ts in self._device_records[device] if ts > day_ago
            ]
            if not self._device_records[device]:
                del self._device_records[device]
        
        logger.debug("[RATE_LIMITER] 清理过期记录完成")
    
    def check_rate_limit(
        self, 
        phone: str, 
        ip: str, 
        device_id: Optional[str] = None
    ) -> Tuple[bool, str]:
        """
        检查是否允许发送验证码
        
        Args:
            phone: 手机号
            ip: 客户端IP
            device_id: 设备ID（可选，但强烈建议携带）
        
        Returns:
            (is_allowed, reject_reason)
        """
        if redis_store.available:
            return self._check_rate_limit_redis(phone, ip, device_id)
        return self._check_rate_limit_memory(phone, ip, device_id)

    def _check_rate_limit_redis(
        self,
        phone: str,
        ip: str,
        device_id: Optional[str] = None,
    ) -> Tuple[bool, str]:
        """Atomically reserve SMS send quota in Redis."""
        now = time.time()
        day_key = time.strftime("%Y%m%d", time.gmtime(now))
        seconds_until_day_end = 86400 - int(now % 86400)

        keys = [
            redis_store.key("sms", "phone", phone, "cooldown"),
            redis_store.key("sms", "phone", phone, "daily", day_key),
            redis_store.key("sms", "ip", ip, "minute"),
            redis_store.key("sms", "ip", ip, "hour"),
        ]
        limits = [
            1,
            self.PHONE_DAILY_LIMIT,
            self.IP_MINUTE_LIMIT,
            self.IP_HOUR_LIMIT,
        ]
        ttls = [
            self.PHONE_COOLDOWN,
            seconds_until_day_end,
            60,
            3600,
        ]

        if device_id:
            keys.append(redis_store.key("sms", "device", device_id, "daily", day_key))
            limits.append(self.DEVICE_DAILY_LIMIT)
            ttls.append(seconds_until_day_end)

        allowed, rejected_key, retry_after = redis_store.eval_rate_limit_script(keys, limits, ttls)
        if allowed:
            return True, ""

        if ":cooldown" in rejected_key:
            logger.info(
                "[RATE_LIMITER] 手机号冷却中 | phone={}****{} | wait={}s",
                phone[:3],
                phone[-4:],
                retry_after,
            )
            return False, f"请{retry_after}秒后再试"
        if ":phone:" in rejected_key and ":daily:" in rejected_key:
            logger.warning("[RATE_LIMITER] 手机号日限额 | phone={}****{}", phone[:3], phone[-4:])
            return False, "该手机号今日发送次数已达上限"
        if ":ip:" in rejected_key and ":minute" in rejected_key:
            logger.warning("[RATE_LIMITER] IP分钟限额 | ip={}", ip)
            return False, "请求过于频繁，请稍后再试"
        if ":ip:" in rejected_key and ":hour" in rejected_key:
            logger.warning("[RATE_LIMITER] IP小时限额 | ip={}", ip)
            return False, "请求过于频繁，请1小时后再试"
        if ":device:" in rejected_key:
            logger.warning("[RATE_LIMITER] 设备日限额 | device={}...", device_id[:8] if device_id else "N/A")
            return False, "设备请求次数已达上限"

        return False, "请求过于频繁，请稍后再试"

    def _check_rate_limit_memory(
        self,
        phone: str,
        ip: str,
        device_id: Optional[str] = None,
    ) -> Tuple[bool, str]:
        with self._lock:
            self._cleanup_old_records()
            now = time.time()
            
            # 1. 检查黑名单
            if ip in self._blacklist_ip:
                logger.warning(f"[RATE_LIMITER] IP黑名单拦截 | ip={ip}")
                return False, "请求被拒绝"
            
            if device_id and device_id in self._blacklist_device:
                logger.warning(f"[RATE_LIMITER] 设备黑名单拦截 | device={device_id[:8]}...")
                return False, "请求被拒绝"
            
            # 2. 检查手机号限制
            phone_records = self._phone_records[phone]
            
            # 60秒冷却
            if phone_records and now - phone_records[-1] < self.PHONE_COOLDOWN:
                wait_seconds = int(self.PHONE_COOLDOWN - (now - phone_records[-1]))
                logger.info(f"[RATE_LIMITER] 手机号冷却中 | phone={phone[:3]}****{phone[-4:]} | wait={wait_seconds}s")
                return False, f"请{wait_seconds}秒后再试"
            
            # 每日上限
            day_ago = now - 86400
            phone_daily_count = sum(1 for ts in phone_records if ts > day_ago)
            if phone_daily_count >= self.PHONE_DAILY_LIMIT:
                logger.warning(f"[RATE_LIMITER] 手机号日限额 | phone={phone[:3]}****{phone[-4:]} | count={phone_daily_count}")
                return False, "该手机号今日发送次数已达上限"
            
            # 3. 检查IP限制
            ip_records = self._ip_records[ip]
            minute_ago = now - 60
            hour_ago = now - 3600
            
            ip_minute_count = sum(1 for ts in ip_records if ts > minute_ago)
            if ip_minute_count >= self.IP_MINUTE_LIMIT:
                logger.warning(f"[RATE_LIMITER] IP分钟限额 | ip={ip} | count={ip_minute_count}")
                return False, "请求过于频繁，请稍后再试"
            
            ip_hour_count = sum(1 for ts in ip_records if ts > hour_ago)
            if ip_hour_count >= self.IP_HOUR_LIMIT:
                logger.warning(f"[RATE_LIMITER] IP小时限额 | ip={ip} | count={ip_hour_count}")
                return False, "请求过于频繁，请1小时后再试"
            
            # 4. 检查设备限制（防代理池核心）
            if device_id:
                device_records = self._device_records[device_id]
                device_daily_count = sum(1 for ts in device_records if ts > day_ago)
                if device_daily_count >= self.DEVICE_DAILY_LIMIT:
                    logger.warning(f"[RATE_LIMITER] 设备日限额 | device={device_id[:8]}... | count={device_daily_count}")
                    return False, "设备请求次数已达上限"
            
            self._phone_records[phone].append(now)
            self._ip_records[ip].append(now)
            if device_id:
                self._device_records[device_id].append(now)
            self._check_auto_block(ip, device_id)

            return True, ""
    
    def record_send(
        self, 
        phone: str, 
        ip: str, 
        device_id: Optional[str] = None
    ) -> None:
        """
        记录一次发送
        """
        # Quota is reserved atomically in check_rate_limit to prevent concurrent
        # requests from slipping through the 60s cooldown.
        if redis_store.available:
            return
        with self._lock:
            # Memory fallback also reserves quota during check_rate_limit.
            return
    
    def _check_auto_block(self, ip: str, device_id: Optional[str]) -> None:
        """检查是否需要自动拉黑"""
        now = time.time()
        hour_ago = now - 3600
        
        # IP 1小时内超过50次 → 拉黑
        ip_hour_count = sum(1 for ts in self._ip_records[ip] if ts > hour_ago)
        if ip_hour_count >= 50:
            self._blacklist_ip.add(ip)
            logger.warning(f"[RATE_LIMITER] 自动拉黑IP | ip={ip} | count={ip_hour_count}")
        
        # 设备1天内超过30次 → 拉黑
        if device_id:
            day_ago = now - 86400
            device_day_count = sum(1 for ts in self._device_records[device_id] if ts > day_ago)
            if device_day_count >= 30:
                self._blacklist_device.add(device_id)
                logger.warning(f"[RATE_LIMITER] 自动拉黑设备 | device={device_id[:8]}... | count={device_day_count}")
    
    def add_to_blacklist(self, ip: Optional[str] = None, device_id: Optional[str] = None) -> None:
        """手动添加黑名单"""
        with self._lock:
            if ip:
                self._blacklist_ip.add(ip)
                logger.info(f"[RATE_LIMITER] 手动添加IP黑名单 | ip={ip}")
            if device_id:
                self._blacklist_device.add(device_id)
                logger.info(f"[RATE_LIMITER] 手动添加设备黑名单 | device={device_id[:8]}...")
    
    def remove_from_blacklist(self, ip: Optional[str] = None, device_id: Optional[str] = None) -> None:
        """从黑名单移除"""
        with self._lock:
            if ip and ip in self._blacklist_ip:
                self._blacklist_ip.remove(ip)
            if device_id and device_id in self._blacklist_device:
                self._blacklist_device.remove(device_id)
    
    def get_stats(self) -> dict:
        """获取统计信息"""
        with self._lock:
            return {
                "phone_records_count": len(self._phone_records),
                "ip_records_count": len(self._ip_records),
                "device_records_count": len(self._device_records),
                "blacklist_ip_count": len(self._blacklist_ip),
                "blacklist_device_count": len(self._blacklist_device),
            }


# 全局单例
sms_rate_limiter = SmsRateLimiter()
