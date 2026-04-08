"""
Email verification service for binding and verifying user email.
"""
import os
import re
import smtplib
import random
from datetime import datetime, timedelta
from email.mime.text import MIMEText
from email.header import Header
from typing import Optional

from loguru import logger
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.email_code import EmailCode

settings = get_settings()


class EmailService:
    CODE_LENGTH = 6
    CODE_EXPIRE_MINUTES = 10
    RATE_LIMIT_SECONDS = 60
    IDEMPOTENT_WINDOW_SECONDS = 5

    EMAIL_REGEX = re.compile(r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$")

    def __init__(self, db: Session):
        self.db = db

    @classmethod
    def is_valid_email(cls, email: str) -> bool:
        normalized = (email or "").strip().lower()
        if not normalized or len(normalized) > 128:
            return False
        return bool(cls.EMAIL_REGEX.match(normalized))

    @staticmethod
    def normalize_email(email: str) -> str:
        return (email or "").strip().lower()

    def can_send_code(self, email: str, purpose: str = "bind_email") -> tuple[bool, Optional[int]]:
        normalized_email = self.normalize_email(email)
        last_code = self.db.query(EmailCode).filter(
            EmailCode.email == normalized_email,
            EmailCode.purpose == purpose,
        ).order_by(EmailCode.created_at.desc()).first()

        if last_code:
            elapsed = (datetime.utcnow() - last_code.created_at).total_seconds()
            if elapsed < self.RATE_LIMIT_SECONDS:
                return False, int(self.RATE_LIMIT_SECONDS - elapsed)

        return True, None

    def create_code(self, email: str, code: str, purpose: str = "bind_email", ip_address: Optional[str] = None) -> EmailCode:
        email_code = EmailCode(
            email=self.normalize_email(email),
            code=code,
            purpose=purpose,
            expires_at=datetime.utcnow() + timedelta(minutes=self.CODE_EXPIRE_MINUTES),
            ip_address=ip_address,
        )

        bind = self.db.get_bind()
        if bind is not None and bind.dialect.name == "sqlite":
            last_row = self.db.query(EmailCode).order_by(EmailCode.id.desc()).first()
            email_code.id = (last_row.id + 1) if last_row and last_row.id else 1

        self.db.add(email_code)
        self.db.commit()
        self.db.refresh(email_code)
        return email_code

    async def send_code(self, email: str, purpose: str = "bind_email", ip_address: Optional[str] = None) -> tuple[bool, str, Optional[str]]:
        normalized_email = self.normalize_email(email)
        if not self.is_valid_email(normalized_email):
            return False, "邮箱格式不正确", None

        recent_code = self.db.query(EmailCode).filter(
            EmailCode.email == normalized_email,
            EmailCode.purpose == purpose,
            EmailCode.used == False,
            EmailCode.expires_at > datetime.utcnow(),
        ).order_by(EmailCode.created_at.desc()).first()

        if recent_code:
            elapsed = (datetime.utcnow() - recent_code.created_at).total_seconds()
            if elapsed < self.IDEMPOTENT_WINDOW_SECONDS:
                logger.info(f"[EMAIL] 幂等复用验证码 | email={normalized_email} | purpose={purpose} | elapsed={elapsed:.1f}s")
                return True, "验证码已发送", recent_code.code

        can_send, wait_seconds = self.can_send_code(normalized_email, purpose)
        if not can_send:
            return False, f"发送过于频繁，请在{wait_seconds}秒后重试", None

        code = self._generate_code()
        debug_mode = os.environ.get("DEBUG", "false").lower() == "true"

        if debug_mode:
            self.create_code(normalized_email, code, purpose, ip_address)
            logger.info(f"[DEV][EMAIL] code for {normalized_email}: {code}")
            return True, "验证码已发送", code

        success, message = self._send_via_smtp(normalized_email, code)
        if not success:
            return False, message, None

        self.create_code(normalized_email, code, purpose, ip_address)
        return True, "验证码已发送", code

    def verify_code(self, email: str, code: str, purpose: str = "bind_email") -> tuple[bool, str]:
        normalized_email = self.normalize_email(email)
        email_code = self.db.query(EmailCode).filter(
            EmailCode.email == normalized_email,
            EmailCode.purpose == purpose,
            EmailCode.code == code,
            EmailCode.used == False,
        ).order_by(EmailCode.created_at.desc()).first()

        if not email_code:
            return False, "验证码错误"

        if datetime.utcnow() > email_code.expires_at:
            return False, "验证码已过期"

        email_code.used = True
        self.db.commit()
        return True, "验证成功"

    def _generate_code(self) -> str:
        return ''.join(str(random.randint(0, 9)) for _ in range(self.CODE_LENGTH))

    def _send_via_smtp(self, email: str, code: str) -> tuple[bool, str]:
        smtp_host = getattr(settings, 'smtp_host', '')
        smtp_port = getattr(settings, 'smtp_port', 465)
        smtp_user = getattr(settings, 'smtp_user', '')
        smtp_password = getattr(settings, 'smtp_password', '')
        smtp_from_email = getattr(settings, 'smtp_from_email', '') or smtp_user
        smtp_from_name = getattr(settings, 'smtp_from_name', 'JobPal')
        smtp_use_tls = getattr(settings, 'smtp_use_tls', False)

        if not smtp_host or not smtp_user or not smtp_password or not smtp_from_email:
            logger.error('[EMAIL] SMTP 配置缺失')
            return False, '邮箱服务未配置'

        subject = 'JobPal 邮箱验证码'
        body = (
            f'你的 JobPal 邮箱验证码是：{code}\n\n'
            f'验证码 {self.CODE_EXPIRE_MINUTES} 分钟内有效，请勿泄露给他人。\n\n'
            '如果这不是你的操作，请忽略本邮件。'
        )

        msg = MIMEText(body, 'plain', 'utf-8')
        msg['Subject'] = Header(subject, 'utf-8')
        msg['From'] = Header(smtp_from_name, 'utf-8').encode() + f' <{smtp_from_email}>'
        msg['To'] = email

        try:
            if smtp_use_tls:
                server = smtplib.SMTP(smtp_host, smtp_port, timeout=15)
                server.starttls()
            else:
                server = smtplib.SMTP_SSL(smtp_host, smtp_port, timeout=15)
            server.login(smtp_user, smtp_password)
            server.sendmail(smtp_from_email, [email], msg.as_string())
            server.quit()
            logger.info(f'[EMAIL] 验证码发送成功 | email={email}')
            return True, '发送成功'
        except Exception as e:
            logger.error(f'[EMAIL] SMTP 发送失败 | email={email} | err={e}')
            return False, '邮箱发送失败，请稍后重试'
