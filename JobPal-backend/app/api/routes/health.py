"""
Health check endpoint.
"""
from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session
from app.database import get_db
from app.schemas.common import HealthResponse

router = APIRouter()


@router.get("/health", response_model=HealthResponse)
async def health_check(db: Session = Depends(get_db)):
    """
    Health check endpoint.
    
    Returns status "ok" if service is running and database is accessible.
    """
    # Simple database connectivity check
    try:
        db.execute(text("SELECT 1"))
    except Exception:
        return HealthResponse(status="degraded")
    
    return HealthResponse(status="ok")
