"""
Request ID Middleware

为每个请求生成唯一的 request_id 和 trace_id，并注入到上下文和响应头中。

支持的请求头：
- X-Request-ID: 短请求ID（用于日志显示）
- X-Trace-ID: 分布式追踪ID（用于跨服务追踪）
- X-Device-ID: 设备标识
"""
import time
import uuid
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import Response
from loguru import logger

from app.utils.request_context import (
    init_context, 
    clear_context, 
    get_request_id, 
    get_trace_id,
    get_context
)

# 请求头名称
REQUEST_ID_HEADER = "X-Request-ID"
TRACE_ID_HEADER = "X-Trace-ID"
DEVICE_ID_HEADER = "X-Device-ID"


class RequestIDMiddleware(BaseHTTPMiddleware):
    """
    Request ID 中间件
    
    功能：
    - 从请求头读取或自动生成 request_id 和 trace_id
    - 将请求上下文注入到 contextvars
    - 将追踪ID添加到响应头
    - 记录请求开始、完成和错误日志
    """
    
    async def dispatch(self, request: Request, call_next) -> Response:
        # 从请求头读取追踪信息
        request_id = request.headers.get(REQUEST_ID_HEADER)
        trace_id = request.headers.get(TRACE_ID_HEADER)
        device_id = request.headers.get(DEVICE_ID_HEADER)
        
        # 自动生成缺失的ID
        if not request_id:
            request_id = str(uuid.uuid4())[:8]
        if not trace_id:
            trace_id = str(uuid.uuid4())
        
        method = request.method
        path = request.url.path
        
        # 初始化请求上下文
        init_context(
            request_id=request_id,
            trace_id=trace_id,
            device_id=device_id,
            endpoint=path,
            method=method,
        )
        
        start_time = time.time()
        
        # 记录请求开始（包含更多上下文）
        logger.info(
            f">>> {method} {path}",
            trace_id=trace_id,
            device_id=device_id,
        )
        
        try:
            response = await call_next(request)
            
            duration_ms = (time.time() - start_time) * 1000
            
            # 记录请求完成
            logger.info(
                f"<<< {method} {path} | status={response.status_code} | {duration_ms:.1f}ms"
            )
            
            # 添加追踪ID到响应头
            response.headers[REQUEST_ID_HEADER] = request_id
            response.headers[TRACE_ID_HEADER] = trace_id
            
            return response
            
        except Exception as e:
            duration_ms = (time.time() - start_time) * 1000
            
            logger.error(
                f"!!! {method} {path} | error={type(e).__name__}: {str(e)[:100]} | {duration_ms:.1f}ms"
            )
            raise
            
        finally:
            clear_context()
