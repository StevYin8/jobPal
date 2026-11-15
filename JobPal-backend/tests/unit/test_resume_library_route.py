import os
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[2]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

os.environ.setdefault("DB_URL", "sqlite:///./test_resume_library_route.db")

import pytest

from app.api.routes import resume_library
from app.database import Base, SessionLocal, engine
from app.models.user import User
from app.models.user_sync import UserResume
from app.schemas.resume_library import ResumeUpdateRequest
from app.services.oss_storage import LocalObjectStorage


class FakeUploadFile:
    def __init__(self, filename: str, data: bytes, content_type: str = "application/pdf"):
        self.filename = filename
        self._data = data
        self.content_type = content_type

    async def read(self):
        return self._data


class FakeStorage:
    def __init__(self):
        self.uploaded = {}
        self.deleted = []

    def upload_bytes(self, object_key, data, content_type):
        self.uploaded[object_key] = (data, content_type)

    def signed_download_url(self, object_key, expires_seconds=900, filename=None, content_type=None):
        return f"https://signed.example.com/{object_key}?expires={expires_seconds}&filename={filename}"

    def delete_object(self, object_key):
        self.deleted.append(object_key)


class FakeRequest:
    headers = {}

    def url_for(self, route_name, **params):
        return f"http://testserver/api/resume-library/{params['resume_id']}/download-file"


@pytest.fixture()
def db():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    session = SessionLocal()
    try:
        user = User(id=2001, provider="phone", provider_user_id="18800001111", phone="18800001111")
        session.add(user)
        session.commit()
        yield session
    finally:
        session.close()


def get_user(db):
    return db.query(User).filter(User.id == 2001).first()


@pytest.mark.asyncio
async def test_resume_upload_list_download_update_delete(monkeypatch, db):
    monkeypatch.setattr(resume_library.get_settings(), "resume_storage_provider", "oss")
    fake_storage = FakeStorage()
    monkeypatch.setattr(resume_library, "_get_storage", lambda: fake_storage)

    user = get_user(db)
    upload = await resume_library.upload_resume(
        request=FakeRequest(),
        file=FakeUploadFile("backend-resume.pdf", b"%PDF-1.4"),
        name="后端工程师简历",
        is_default=False,
        user=user,
        db=db,
    )

    assert upload.resume.name == "后端工程师简历"
    assert upload.resume.is_default is True
    assert upload.resume.has_file is True
    assert len(fake_storage.uploaded) == 1

    listed = await resume_library.list_resumes(user=user, db=db)
    assert listed.total == 1
    assert listed.resumes[0].file_type == "PDF"

    resume_id = upload.resume.id
    renamed = await resume_library.update_resume(
        resume_id=resume_id,
        request=ResumeUpdateRequest(name="Java 后端投递版", is_default=True),
        user=user,
        db=db,
    )
    assert renamed.name == "Java 后端投递版"
    assert renamed.is_default is True

    download = await resume_library.get_resume_download_url(resume_id=resume_id, request=FakeRequest(), user=user, db=db)
    assert download.download_url.startswith("https://signed.example.com/users/2001/resumes/")

    deleted = await resume_library.delete_resume(resume_id=resume_id, user=user, db=db)
    assert deleted.id == resume_id
    assert fake_storage.deleted
    remaining = db.query(UserResume).filter(UserResume.user_id == user.id, UserResume.is_deleted == False).all()  # noqa: E712
    assert remaining == []


def test_local_object_storage_upload_read_delete(tmp_path):
    storage = LocalObjectStorage(root_dir=str(tmp_path))
    object_key = "users/2001/resumes/resume-1/original.pdf"

    storage.upload_bytes(object_key, b"%PDF-1.4 local", "application/pdf")

    path = storage.local_file_path(object_key)
    assert path.read_bytes() == b"%PDF-1.4 local"

    storage.delete_object(object_key)
    assert not path.exists()


def test_oss_canonical_headers_include_x_oss_headers():
    storage = resume_library.OSSObjectStorage(
        access_key_id="test-ak",
        access_key_secret="test-secret",
        bucket="jobpal-resumes-prod",
        endpoint="https://oss-cn-beijing.aliyuncs.com",
    )

    canonical_headers = storage._canonical_oss_headers(
        {
            "Date": "Tue, 16 Jun 2026 02:00:00 GMT",
            "X-OSS-Meta-Name": "  Alice   Smith  ",
            "x-oss-server-side-encryption": "AES256",
        }
    )

    assert canonical_headers == "x-oss-meta-name:Alice Smith\nx-oss-server-side-encryption:AES256\n"
