"""API route modules."""
from app.api.routes.health import router as health_router
from app.api.routes.resume import router as resume_router
from app.api.routes.resume_library import router as resume_library_router
from app.api.routes.jd import router as jd_router
from app.api.routes.interview import router as interview_router
from app.api.routes.usage import router as usage_router
from app.api.routes.stream import router as stream_router
from app.api.routes.chat import router as chat_router
from app.api.routes.auth import router as auth_router
from app.api.routes.ocr import router as ocr_router
from app.api.routes.sync import router as sync_router
from app.api.routes.payment import router as payment_router
from app.api.routes.redeem_code import router as redeem_code_router
from app.api.routes.career_profile import router as career_profile_router
from app.api.routes.job import router as job_router
from app.api.routes.public_job import router as public_job_router
from app.api.routes.admin import router as admin_router
from app.api.routes.saved_jobs import router as saved_jobs_router
from app.api.routes.agent_memory import router as agent_memory_router
from app.api.routes.agent import router as agent_router
from app.api.routes.jojo_tools import router as jojo_tools_router

__all__ = [
    "health_router", 
    "resume_router", 
    "resume_library_router",
    "jd_router", 
    "interview_router", 
    "usage_router", 
    "stream_router", 
    "chat_router", 
    "auth_router", 
    "ocr_router", 
    "sync_router", 
    "payment_router", 
    "redeem_code_router",
    "career_profile_router",
    "job_router",
    "public_job_router",
    "admin_router",
    "saved_jobs_router",
    "agent_memory_router",
    "agent_router",
    "jojo_tools_router",
]
