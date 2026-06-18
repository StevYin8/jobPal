import asyncio
import os
import sys
import json
from datetime import datetime
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[2]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

os.environ.setdefault("DEBUG", "true")
os.environ.setdefault("DB_URL", "sqlite:///./test_resume_library_profile_sync.db")

from app.database import Base, engine, SessionLocal
from app.models.user import User
from app.models.user_sync import UserResume
from app.api.routes.auth import get_user_profile_by_token, update_user_profile_by_token
from app.api.routes.resume_library import resync_resume_profile
from app.services.resume_profile_sync import parse_resume_profile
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


def test_resume_profile_parser_keeps_all_work_and_education_entries():
    resume = """
张三
北京
工作经历
2024.01 - 至今 字节跳动科技有限公司 后端开发工程师
负责推荐系统接口和数据链路优化。
2022.07 - 2023.12 携程集团 Java 开发工程师
参与订单系统重构，支持高峰流量。
2021.03 - 2022.06 北京某某网络有限公司 实习生
负责后台管理系统功能开发。
教育经历
2020.09 - 2022.06 清华大学 软件工程 硕士
2016.09 - 2020.06 北京大学 计算机科学 本科
技能
Java、Python、SQL、Docker
"""

    profile = parse_resume_profile(resume)

    assert len(profile.experiences or []) == 3
    assert [item.company for item in profile.experiences] == [
        "字节跳动科技有限公司",
        "携程集团",
        "北京某某网络有限公司",
    ]
    assert len(profile.educations or []) == 2
    assert [item.school for item in profile.educations] == ["清华大学", "北京大学"]


def test_resync_resume_profile_overwrites_existing_career_profile(monkeypatch):
    reset_db()
    user = seed_user()
    old_profile = {
        "headline": "旧职业定位",
        "bio": "旧简介",
        "location": "上海",
        "years_of_experience": 9,
        "skills": [{"name": "OldSkill", "level": 3, "category": "general"}],
        "educations": [],
        "experiences": [{"id": "old-exp", "company": "旧公司", "position": "旧职位"}],
        "projects": [],
    }

    db = SessionLocal()
    try:
        db_user = db.query(User).filter(User.id == user.id).first()
        db_user.career_profile_data = json.dumps(old_profile, ensure_ascii=False)
        resume = UserResume(
            user_id=user.id,
            client_id="resume-overwrite",
            name="覆盖测试简历",
            file_type="TXT",
            file_size="1 KB",
            original_file_name="overwrite.txt",
            content_type="text/plain",
            storage_provider="local",
            object_key="users/1001/resumes/overwrite/original.txt",
            is_default=True,
            is_deleted=False,
            client_created_at=datetime.utcnow(),
            client_updated_at=datetime.utcnow(),
            last_updated=datetime.utcnow(),
        )
        db.add(resume)
        db.commit()

        class FakeStorage:
            def download_bytes(self, _object_key):
                return """
李四
深圳
工作经历
2023.01 - 至今 深圳新公司科技有限公司 Python 开发工程师
负责数据平台建设。
教育经历
2018.09 - 2022.06 复旦大学 软件工程 本科
技能
Python、FastAPI、PostgreSQL
""".encode("utf-8")

        monkeypatch.setattr("app.api.routes.resume_library._get_storage", lambda: FakeStorage())

        response = asyncio.run(resync_resume_profile(resume_id="resume-overwrite", user=db_user, db=db))
        db.refresh(db_user)
        saved_profile = json.loads(db_user.career_profile_data)

        assert response.changed is True
        assert saved_profile["headline"] != "旧职业定位"
        assert saved_profile["experiences"][0]["company"] == "深圳新公司科技有限公司"
        assert saved_profile["educations"][0]["school"] == "复旦大学"
        assert saved_profile["skills"][0]["name"] == "Python"
        assert all(skill["name"] != "OldSkill" for skill in saved_profile["skills"])
    finally:
        db.close()
