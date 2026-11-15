"""
JobPal AI Backend - Main Application Entry Point

FastAPI application for JobPal iOS app AI features including:
- Resume optimization
- JD matching analysis
- JD parsing
- Interview information parsing
"""
import sys
from pathlib import Path
from contextlib import asynccontextmanager
from fastapi import FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, Response
from fastapi.staticfiles import StaticFiles
from loguru import logger

from app.config import get_settings
from app.database import engine, Base
from app.api.routes import health_router, resume_router, resume_library_router, jd_router, interview_router, usage_router, stream_router, chat_router, auth_router, ocr_router, sync_router, payment_router, redeem_code_router, career_profile_router, job_router, public_job_router, admin_router, saved_jobs_router, agent_memory_router, agent_router, jojo_tools_router
from app.middleware import RequestIDMiddleware
from app.utils.request_context import request_id_filter
from app.services.public_api_guard import PublicApiLimitExceeded, public_jobs_guard
from app.api.routes.jojo_runs import router as jojo_runs_router

settings = get_settings()
APP_DIR = Path(__file__).resolve().parent

# Configure logging
logger.remove()

# Console output with request_id
logger.add(
    sys.stdout,
    level=settings.log_level.upper(),
    format="<green>{time:YYYY-MM-DD HH:mm:ss}</green> | <level>{level: <8}</level> | <yellow>{extra[request_id]}</yellow> | <cyan>{name}</cyan>:<cyan>{function}</cyan>:<cyan>{line}</cyan> - <level>{message}</level>",
    filter=request_id_filter
)

# File output (for production)
import os
log_dir = os.environ.get("LOG_DIR", "/var/log/jobpal")
if os.path.exists(log_dir) or os.environ.get("ENABLE_FILE_LOG"):
    try:
        os.makedirs(log_dir, exist_ok=True)
        logger.add(
            f"{log_dir}/jobpal.log",
            level=settings.log_level.upper(),
            format="{time:YYYY-MM-DD HH:mm:ss} | {level: <8} | {extra[request_id]} | {name}:{function}:{line} - {message}",
            rotation="10 MB",      # 每 10MB 轮转
            retention="7 days",    # 保留 7 天
            compression="gz",      # 压缩旧日志
            enqueue=True,          # 异步写入
            filter=request_id_filter
        )
        logger.info(f"File logging enabled: {log_dir}/jobpal.log")
    except Exception as e:
        logger.warning(f"Could not setup file logging: {e}")

# OpenObserve integration (optional)
openobserve_url = os.environ.get("OPENOBSERVE_URL")
if openobserve_url:
    try:
        from app.utils.openobserve_handler import create_openobserve_handler
        handler = create_openobserve_handler(
            url=openobserve_url,
            org=os.environ.get("OPENOBSERVE_ORG", "default"),
            stream=os.environ.get("OPENOBSERVE_STREAM", "jobpal"),
            username=os.environ.get("OPENOBSERVE_USER", "admin@jobpal.com"),
            password=os.environ.get("OPENOBSERVE_PASSWORD", "JobPal2024!"),
        )
        logger.add(handler, level="INFO")
        logger.info(f"OpenObserve logging enabled: {openobserve_url}")
    except Exception as e:
        logger.warning(f"Could not setup OpenObserve logging: {e}")


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan handler."""
    # Startup
    logger.info("Starting JobPal AI Backend...")
    
    # Create database tables if they don't exist
    # In production, use Alembic migrations instead
    Base.metadata.create_all(bind=engine)
    logger.info("Database tables initialized")
    
    # Start scraper scheduler only when explicitly enabled in web process
    from app.services.scheduler import start_scheduler, shutdown_scheduler
    from app.services.agent.memory_maintenance_scheduler import (
        shutdown_memory_maintenance_scheduler,
        start_memory_maintenance_scheduler,
    )
    
    scheduler = start_scheduler(
        enabled=settings.scraper_scheduler_enabled and settings.scraper_run_in_web,
        hour=settings.scraper_schedule_hour,
        minute=settings.scraper_schedule_minute,
        max_pages=settings.scraper_max_pages,
        fetch_details=settings.scraper_fetch_details,
        max_days=settings.scraper_max_days,
        proxy_url=settings.scraper_proxy_url or None,
    )
    if scheduler:
        logger.info("Scraper scheduler started inside web process")
    else:
        logger.info("Scraper scheduler not started in web process")

    memory_scheduler = start_memory_maintenance_scheduler(
        enabled=settings.memory_maintenance_enabled and settings.memory_maintenance_run_in_web,
        hour=settings.memory_maintenance_hour,
        minute=settings.memory_maintenance_minute,
    )
    if memory_scheduler:
        logger.info("Jojo memory maintenance scheduler started inside web process")
    
    yield
    
    # Shutdown
    logger.info("Shutting down JobPal AI Backend...")
    shutdown_scheduler(wait=True)
    shutdown_memory_maintenance_scheduler(wait=True)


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


@app.exception_handler(Exception)
async def unhandled_exception_handler(request: Request, exc: Exception):
    """Return JSON for unexpected API failures instead of plain text 500."""
    logger.exception("Unhandled exception on {} {}: {}", request.method, request.url.path, exc)
    return JSONResponse(
        status_code=500,
        content={"detail": "服务暂不可用，请稍后重试"},
    )


@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    """Log controlled server-side failures that FastAPI would otherwise return quietly."""
    if exc.status_code >= 500:
        logger.error(
            "HTTPException on {} {} | status={} | detail={}",
            request.method,
            request.url.path,
            exc.status_code,
            exc.detail,
        )
    return JSONResponse(status_code=exc.status_code, content={"detail": exc.detail})


@app.exception_handler(PublicApiLimitExceeded)
async def public_api_limit_handler(request: Request, exc: PublicApiLimitExceeded):
    return JSONResponse(
        status_code=429,
        headers={"Retry-After": str(exc.retry_after)},
        content={
            "detail": exc.message,
            "retry_after": exc.retry_after,
        },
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
app.add_middleware(GZipMiddleware, minimum_size=1024)


@app.middleware("http")
async def public_jobs_rate_limit_middleware(request: Request, call_next):
    try:
        public_jobs_guard.check_request_rate(request)
    except PublicApiLimitExceeded as exc:
        return JSONResponse(
            status_code=429,
            headers={"Retry-After": str(exc.retry_after)},
            content={
                "detail": exc.message,
                "retry_after": exc.retry_after,
            },
        )
    return await call_next(request)


@app.middleware("http")
async def web_static_cache_middleware(request: Request, call_next):
    response = await call_next(request)
    if request.url.path.startswith("/web-assets/"):
        response.headers.setdefault("Cache-Control", "public, max-age=31536000, immutable")
    return response

# Add Request ID middleware (must be after CORS)
app.add_middleware(RequestIDMiddleware)

app.mount(
    "/web-assets",
    StaticFiles(directory=APP_DIR / "web" / "assets"),
    name="web-assets",
)

# Include routers
app.include_router(health_router, prefix="/api")
app.include_router(resume_router, prefix="/api")
app.include_router(resume_library_router, prefix="/api")
app.include_router(jd_router, prefix="/api")
app.include_router(interview_router, prefix="/api")
app.include_router(usage_router, prefix="/api")
app.include_router(stream_router, prefix="/api")
app.include_router(chat_router, prefix="/api")
app.include_router(auth_router, prefix="/api")
app.include_router(ocr_router, prefix="/api")
app.include_router(sync_router, prefix="/api")
app.include_router(payment_router, prefix="/api")
app.include_router(redeem_code_router, prefix="/api")
app.include_router(career_profile_router, prefix="/api")
app.include_router(job_router, prefix="/api")
app.include_router(public_job_router, prefix="/api")
app.include_router(admin_router, prefix="/api")
app.include_router(saved_jobs_router, prefix="/api")
app.include_router(agent_memory_router, prefix="/api")
app.include_router(agent_router, prefix="/api")
app.include_router(jojo_tools_router, prefix="/api")
app.include_router(jojo_runs_router, prefix="/api")


def render_web_page(initial_route: str = "jobs") -> str:
    """Render the shared web shell with the correct first paint route."""
    html = (APP_DIR / "web" / "jobs.html").read_text(encoding="utf-8")
    if initial_route == "home":
        return (
            html
            .replace("<title>JobPal 搜索</title>", "<title>JobPal 首页</title>")
            .replace('<a data-nav="home" href="/">首页</a>', '<a data-nav="home" class="active" href="/">首页</a>')
            .replace('<a data-nav="jobs" class="active" href="/jobs">搜索</a>', '<a data-nav="jobs" href="/jobs">搜索</a>')
            .replace('<section class="page" id="homePage" hidden>', '<section class="page" id="homePage">')
            .replace('<section class="page" id="jobsPage">', '<section class="page" id="jobsPage" hidden>')
        )
    return html


@app.get("/", response_class=HTMLResponse)
async def root():
    """Serve the public JobPal web homepage."""
    return render_web_page("home")


@app.head("/", include_in_schema=False)
async def root_head():
    """Confirm the homepage exists for HEAD checks without redirecting to /jobs."""
    return Response(status_code=200)


@app.get("/login", response_class=HTMLResponse)
async def login_page():
    """Serve the JobPal web login page."""
    return (APP_DIR / "web" / "login.html").read_text(encoding="utf-8")


@app.get("/jobs", response_class=HTMLResponse)
async def public_jobs_page():
    """Serve the public JobPal jobs search page."""
    return render_web_page("jobs")


@app.head("/jobs", include_in_schema=False)
async def public_jobs_head():
    """Confirm the public jobs page exists for HEAD checks."""
    return Response(status_code=200)


@app.get("/favicon.ico", include_in_schema=False)
async def favicon():
    """Serve the JobPal favicon at the browser default path."""
    return FileResponse(
        APP_DIR / "web" / "assets" / "jobpal-logo-128.webp",
        media_type="image/webp",
        headers={"Cache-Control": "public, max-age=31536000, immutable"},
    )


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "app.main:app",
        host=settings.host,
        port=settings.port,
        reload=True,
        log_level=settings.log_level
    )
