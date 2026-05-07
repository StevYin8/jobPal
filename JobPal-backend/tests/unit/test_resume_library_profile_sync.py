import asyncio
import os
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[2]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

os.environ.setdefault("DEBUG", "true")
os.environ.setdefault("DB_URL", "sqlite:///./test_resume_library_profile_sync.db")

from app.database import Base, engine, SessionLocal
from app.models.user import User
from app.api.routes.auth import get_user_profile_by_token, update_user_profile_by_token
from starlette.requests import Request


def reset_db():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)


def seed_user() -> User:
    db = SessionLocal()
    try:
        user = User(
            id=1001,
            provider="phone",
            provider_user_id="18812345678",
            phone="18812345678",
            nickname="resume-user",
        )
        db.add(user)
        db.commit()
        db.refresh(user)
        return user
    finally:
        db.close()


def fake_request(method: str, body: bytes = b"", token: str = "Bearer fake-token"):
    async def receive():
        return {"type": "http.request", "body": body, "more_body": False}

    return Request(
        {
            "type": "http",
            "method": method,
            "headers": [(b"authorization", token.encode("utf-8"))],
            "path": "/api/auth/user/profile",
        },
        receive=receive,
    )


def test_user_profile_resume_library_roundtrip(monkeypatch):
    reset_db()
    seed_user()

    def fake_get_current_user_from_token(_authorization, db):
        user = db.query(User).filter(User.id == 1001).first()
        assert user is not None
        return user

    monkeypatch.setattr("app.api.routes.auth.get_current_user_from_token", fake_get_current_user_from_token)

    payload = {
        "resume_library": {
            "resumes": [
                {
                    "id": "4C2BC766-0F9B-4B43-8D01-9E4A8B5C1021",
                    "name": "产品经理简历",
                    "file_type": "PDF",
                    "file_size": "128 KB",
                    "file_name": "resume.pdf",
                    "file_content_base64": "dGVzdC1yZXN1bWU=",
                    "is_default": True,
                }
            ]
        }
    }

    req = fake_request("PUT", body=__import__("json").dumps(payload).encode("utf-8"))
    db = SessionLocal()
    try:
        result = asyncio.run(update_user_profile_by_token(req=req, db=db))
        assert result["success"] is True
        assert result["resume_library"]["resumes"][0]["name"] == "产品经理简历"
    finally:
        db.close()

    req_get = fake_request("GET")
    db = SessionLocal()
    try:
        profile = asyncio.run(get_user_profile_by_token(req=req_get, db=db))
        assert profile["resume_library"]["resumes"][0]["file_name"] == "resume.pdf"
        assert profile["resume_library"]["resumes"][0]["file_content_base64"] == "dGVzdC1yZXN1bWU="
    finally:
        db.close()
