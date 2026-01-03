"""Middleware package for JobPal backend."""
from app.middleware.request_id import RequestIDMiddleware

__all__ = ["RequestIDMiddleware"]
