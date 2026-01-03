"""API request/response schemas."""
from app.schemas.common import APIResponse, APIError, ErrorCode
from app.schemas.resume import ResumeOptimizeRequest, ResumeOptimizeResponse, OptimizedResume, ProjectItem
from app.schemas.jd import JDMatchRequest, JDMatchResponse, JDParseRequest, JDParseResponse
from app.schemas.interview import InterviewParseRequest, InterviewParseResponse
from app.schemas.chat import ChatRequest, ChatResponse, ChatMessage, UsageInfo

__all__ = [
    "APIResponse",
    "APIError", 
    "ErrorCode",
    "ResumeOptimizeRequest",
    "ResumeOptimizeResponse",
    "OptimizedResume",
    "ProjectItem",
    "JDMatchRequest",
    "JDMatchResponse",
    "JDParseRequest",
    "JDParseResponse",
    "InterviewParseRequest",
    "InterviewParseResponse",
    "ChatRequest",
    "ChatResponse",
    "ChatMessage",
    "UsageInfo",
]
