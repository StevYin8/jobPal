#!/usr/bin/env python3
"""
邮箱绑定与鉴权冒烟测试。
运行：python3 tests/test_email_auth.py
"""
import os
import sys
import asyncio
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

os.environ.setdefault("DEBUG", "true")
os.environ.setdefault("DB_URL", "sqlite:///./test_email_auth.db")

from app.database import Base, engine, SessionLocal
from app.models.user import User
from app.models.email_code import EmailCode


def reset_db():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)


def create_user(provider_user_id: str = "anon-email-test") -> User:
    db = SessionLocal()
    try:
        user = User(
            id=1,
            provider="anonymous",
            provider_user_id=provider_user_id,
            nickname="tester",
        )
        db.add(user)
        db.commit()
        db.refresh(user)
        return user
    finally:
        db.close()


def fetch_latest_code(email: str) -> str:
    db = SessionLocal()
    try:
        row = db.query(EmailCode).filter(EmailCode.email == email).order_by(EmailCode.created_at.desc()).first()
        assert row is not None, "email code should exist"
        return row.code
    finally:
        db.close()


def test_email_bind_flow():
    reset_db()
    user = create_user()

    from app.api.routes.auth import create_access_token
    from app.services.email_service import EmailService

    email = "bind@example.com"
    token = create_access_token(user.id, user.provider_user_id)

    db = SessionLocal()
    try:
        email_service = EmailService(db)
        success, message, _ = asyncio.run(email_service.send_code(email, purpose="bind_email", ip_address="127.0.0.1"))
        assert success is True, message
    finally:
        db.close()

    code = fetch_latest_code(email)

    db = SessionLocal()
    try:
        from app.api.routes.auth import verify_token
        payload = verify_token(token)
        authed_user = db.query(User).filter(User.id == payload["user_id"]).first()
        assert authed_user is not None

        email_service = EmailService(db)
        is_valid, message = email_service.verify_code(email, code, purpose="bind_email")
        assert is_valid is True, message

        authed_user.email = email
        authed_user.email_verified = True
        db.commit()
        db.refresh(authed_user)

        assert authed_user.email == email
        assert authed_user.email_verified is True
    finally:
        db.close()

    print("✅ email bind core flow passed")


if __name__ == "__main__":
    test_email_bind_flow()
