"""
Request ID Middleware

为每个请求生成唯一的 request_id，并注入到上下文和响应头中。
支持从请求头 X-Request-ID 读取（用于分布式追踪）。
"""
import time
import uuid
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import Response
from loguru import logger

from app.utils.request_context import set_request_id, clear_request_id, get_request_id

# 请求头名称
REQUEST_ID_HEADER = "X-Request-ID"


class RequestIDMiddleware(BaseHTTPMiddleware):
    """
    Request ID 中间件
    
    功能：
    - 从请求头读取或自动生成 request_id
    - 将 request_id 注入到上下文变量中
    - 将 request_id 添加到响应头
    - 记录请求开始和结束日志
    """
    
    async def dispatch(self, request: Request, call_next) -> Response:
        # 优先使用客户端传递的 request_id（用于分布式追踪）
        request_id = request.headers.get(REQUEST_ID_HEADER)
        if not request_id:
            request_id = str(uuid.uuid4())[:8]  # 生成短 UUID
        
        # 设置到上下文
        set_request_id(request_id)
        
        # 记录请求开始
        start_time = time.time()
        method = request.method
        path = request.url.path
        
        logger.info(f"Request started: {method} {path}")
        
        try:
            # 处理请求
            response = await call_next(request)
            
            # 计算耗时
            duration_ms = (time.time() - start_time) * 1000
            
            # 记录请求完成
            logger.info(
                f"Request completed: {method} {path} | "
                f"status={response.status_code} | "
                f"duration={duration_ms:.2f}ms"
            )
            
            # 添加 request_id 到响应头
            response.headers[REQUEST_ID_HEADER] = request_id
            
            return response
            
        except Exception as e:
            # 计算耗时
            duration_ms = (time.time() - start_time) * 1000
            
            # 记录请求错误
            logger.error(
                f"Request failed: {method} {path} | "
                f"error={str(e)} | "
                f"duration={duration_ms:.2f}ms"
            )
            raise
            
        finally:
            # 清理上下文
            clear_request_id()
