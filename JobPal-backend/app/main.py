"""
JobPal AI Backend - Main Application Entry Point

FastAPI application for JobPal iOS app AI features including:
- Resume optimization
- JD matching analysis
- JD parsing
- Interview information parsing
"""
import sys
from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from loguru import logger

from app.config import get_settings
from app.database import engine, Base
from app.api.routes import health_router, resume_router, jd_router, interview_router, usage_router, stream_router, chat_router

settings = get_settings()

# Configure logging
logger.remove()
logger.add(
    sys.stdout,
    level=settings.log_level.upper(),
    format="<green>{time:YYYY-MM-DD HH:mm:ss}</green> | <level>{level: <8}</level> | <cyan>{name}</cyan>:<cyan>{function}</cyan>:<cyan>{line}</cyan> - <level>{message}</level>"
)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan handler."""
    # Startup
    logger.info("Starting JobPal AI Backend...")
    
    # Create database tables if they don't exist
    # In production, use Alembic migrations instead
    Base.metadata.create_all(bind=engine)
    logger.info("Database tables initialized")
    
    yield
    
    # Shutdown
    logger.info("Shutting down JobPal AI Backend...")


# Create FastAPI application
app = FastAPI(
    title="JobPal AI Backend",
    description="AI-powered backend for JobPal iOS app - Resume optimization, JD matching, and more",
    version="1.0.0",
    lifespan=lifespan,
    docs_url="/api/docs",
    redoc_url="/api/redoc",
    openapi_url="/api/openapi.json"
)

# Configure CORS
origins = settings.allow_origins.split(",") if settings.allow_origins != "*" else ["*"]
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Include routers
app.include_router(health_router, prefix="/api")
app.include_router(resume_router, prefix="/api")
app.include_router(jd_router, prefix="/api")
app.include_router(interview_router, prefix="/api")
app.include_router(usage_router, prefix="/api")
app.include_router(stream_router, prefix="/api")
app.include_router(chat_router, prefix="/api")


@app.get("/")
async def root():
    """Root endpoint redirect to API docs."""
    return {
        "message": "JobPal AI Backend",
        "docs": "/api/docs",
        "health": "/api/health"
    }


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "app.main:app",
        host=settings.host,
        port=settings.port,
        reload=True,
        log_level=settings.log_level
    )
