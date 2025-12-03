"""
Request Context Management

使用 contextvars 在整个请求生命周期中传递 request_id，
使得所有日志都能自动包含当前请求的唯一标识符。
"""
import uuid
from contextvars import ContextVar
from typing import Optional

# 请求 ID 上下文变量
_request_id_ctx: ContextVar[Optional[str]] = ContextVar("request_id", default=None)


def get_request_id() -> Optional[str]:
    """获取当前请求的 request_id"""
    return _request_id_ctx.get()


def set_request_id(request_id: Optional[str] = None) -> str:
    """
    设置当前请求的 request_id
    如果没有提供，则自动生成一个新的 UUID
    """
    if request_id is None:
        request_id = str(uuid.uuid4())[:8]  # 使用短 UUID，更易读
    _request_id_ctx.set(request_id)
    return request_id


def clear_request_id() -> None:
    """清除当前请求的 request_id"""
    _request_id_ctx.set(None)


def request_id_filter(record: dict) -> bool:
    """
    Loguru filter，将 request_id 注入到日志记录中
    """
    record["extra"]["request_id"] = get_request_id() or "-"
    return True
