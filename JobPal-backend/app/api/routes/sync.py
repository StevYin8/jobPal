"""
Data sync routes for cloud synchronization.
"""
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, Header
from sqlalchemy.orm import Session
from sqlalchemy import Column, BigInteger, String, DateTime, Text
from pydantic import BaseModel
from typing import Optional, List, Any
from loguru import logger
import json

from app.api.dependencies import get_db
from app.models.user import User
from app.database import Base

router = APIRouter(prefix="/sync", tags=["Sync"])


# Sync data model
class SyncData(Base):
    """Store user sync data."""
    __tablename__ = "sync_data"
    
    id = Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = Column(BigInteger, nullable=False, index=True)
    data_json = Column(Text, nullable=False)
    created_at = Column(DateTime, nullable=False, default=datetime.utcnow)
    updated_at = Column(DateTime, nullable=False, default=datetime.utcnow, onupdate=datetime.utcnow)


class SyncDataRequest(BaseModel):
    """Sync data upload request."""
    jobs: List[Any] = []
    resumes: List[Any] = []
    mbtiResults: List[Any] = []
    savedJobIds: List[str] = []
    settings: dict = {}
    syncTime: str


class SyncDataResponse(BaseModel):
    """Sync data response."""
    success: bool
    message: str
    syncTime: Optional[str] = None


def get_user_from_token(authorization: str, db: Session) -> User:
    """Extract and validate user from JWT token."""
    import jwt
    from app.config import get_settings
    
    settings = get_settings()
    
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid authorization header")
    
    token = authorization.replace("Bearer ", "")
    
    try:
        payload = jwt.decode(token, settings.secret_key or "your-secret-key", algorithms=["HS256"])
        anonymous_id = payload.get("anonymous_id")
        if not anonymous_id:
            raise HTTPException(status_code=401, detail="Invalid token")
        
        user = db.query(User).filter(User.anonymous_id == anonymous_id).first()
        if not user:
            raise HTTPException(status_code=404, detail="User not found")
        
        return user
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=401, detail="Token expired")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=401, detail="Invalid token")


@router.post("/upload", response_model=SyncDataResponse)
async def upload_sync_data(
    data: SyncDataRequest,
    authorization: str = Header(...),
    db: Session = Depends(get_db)
):
    """
    Upload user data for cloud sync.
    """
    user = get_user_from_token(authorization, db)
    
    try:
        # Check if sync data exists for user
        existing = db.query(SyncData).filter(SyncData.user_id == user.id).first()
        
        data_json = json.dumps(data.model_dump(), ensure_ascii=False)
        
        if existing:
            existing.data_json = data_json
            existing.updated_at = datetime.utcnow()
        else:
            sync_data = SyncData(
                user_id=user.id,
                data_json=data_json
            )
            db.add(sync_data)
        
        db.commit()
        
        logger.info(f"Sync data uploaded for user {user.id}")
        
        return SyncDataResponse(
            success=True,
            message="数据同步成功",
            syncTime=datetime.utcnow().isoformat()
        )
    except Exception as e:
        logger.error(f"Sync upload error: {e}")
        raise HTTPException(status_code=500, detail=f"同步失败: {str(e)}")


@router.get("/download")
async def download_sync_data(
    authorization: str = Header(...),
    db: Session = Depends(get_db)
):
    """
    Download user data from cloud.
    """
    user = get_user_from_token(authorization, db)
    
    try:
        sync_data = db.query(SyncData).filter(SyncData.user_id == user.id).first()
        
        if not sync_data:
            return {
                "jobs": [],
                "resumes": [],
                "mbtiResults": [],
                "savedJobIds": [],
                "settings": {},
                "syncTime": None
            }
        
        data = json.loads(sync_data.data_json)
        logger.info(f"Sync data downloaded for user {user.id}")
        
        return data
    except Exception as e:
        logger.error(f"Sync download error: {e}")
        raise HTTPException(status_code=500, detail=f"获取同步数据失败: {str(e)}")


@router.delete("/clear")
async def clear_sync_data(
    authorization: str = Header(...),
    db: Session = Depends(get_db)
):
    """
    Clear user sync data from cloud.
    """
    user = get_user_from_token(authorization, db)
    
    try:
        db.query(SyncData).filter(SyncData.user_id == user.id).delete()
        db.commit()
        
        logger.info(f"Sync data cleared for user {user.id}")
        
        return {"success": True, "message": "云端数据已清除"}
    except Exception as e:
        logger.error(f"Sync clear error: {e}")
        raise HTTPException(status_code=500, detail=f"清除数据失败: {str(e)}")
