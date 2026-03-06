"""
Common API response schemas and error codes.
"""
from typing import Any, Optional, Generic, TypeVar
from pydantic import BaseModel
from enum import Enum


class ErrorCode(str, Enum):
    """Standardized error codes."""
    MISSING_USER_ID = "MISSING_USER_ID"
    RATE_LIMIT_EXCEEDED = "RATE_LIMIT_EXCEEDED"
    PERMISSION_DENIED = "PERMISSION_DENIED"
    INVALID_INPUT = "INVALID_INPUT"
    MODEL_ERROR = "MODEL_ERROR"
    OUTPUT_SCHEMA_INVALID = "OUTPUT_SCHEMA_INVALID"
    OUTPUT_EMPTY = "OUTPUT_EMPTY"
    OUTPUT_PARSE_FAILED = "OUTPUT_PARSE_FAILED"
    INTERNAL_ERROR = "INTERNAL_ERROR"
    URL_FETCH_ERROR = "URL_FETCH_ERROR"


class APIError(BaseModel):
    """Error object in API response."""
    code: str
    message: str
    details: Optional[dict] = None


T = TypeVar("T")


class APIResponse(BaseModel, Generic[T]):
    """
    Unified API response format.
    
    Success:
        {"success": true, "data": {...}, "error": null}
    
    Error:
        {"success": false, "data": null, "error": {"code": "...", "message": "..."}}
    """
    success: bool
    data: Optional[T] = None
    error: Optional[APIError] = None
    
    @classmethod
    def ok(cls, data: T) -> "APIResponse[T]":
        """Create a successful response."""
        return cls(success=True, data=data, error=None)
    
    @classmethod
    def fail(cls, code: str, message: str, details: Optional[dict] = None) -> "APIResponse":
        """Create an error response."""
        return cls(
            success=False,
            data=None,
            error=APIError(code=code, message=message, details=details)
        )


class HealthResponse(BaseModel):
    """Health check response."""
    status: str = "ok"
