"""
Request Context Management

使用 contextvars 在整个请求生命周期中传递请求追踪信息，
使得所有日志都能自动包含当前请求的唯一标识符和上下文。

支持的上下文信息：
- request_id: 唯一请求标识（8位短UUID）
- trace_id: 分布式追踪ID（完整UUID，用于跨服务追踪）
- user_id: 当前用户ID
- device_id: 设备标识
- endpoint: 请求的API端点
"""
import uuid
from contextvars import ContextVar
from typing import Optional, Dict, Any
from dataclasses import dataclass, field


@dataclass
class RequestContext:
    """请求上下文数据"""
    request_id: str = "-"
    trace_id: str = "-"
    user_id: Optional[str] = None
    device_id: Optional[str] = None
    endpoint: Optional[str] = None
    method: Optional[str] = None
    extra: Dict[str, Any] = field(default_factory=dict)


# 请求上下文变量
_request_ctx: ContextVar[RequestContext] = ContextVar(
    "request_context", 
    default=RequestContext()
)


def get_context() -> RequestContext:
    """获取当前请求的完整上下文"""
    return _request_ctx.get()


def get_request_id() -> str:
    """获取当前请求的 request_id"""
    return _request_ctx.get().request_id


def get_trace_id() -> str:
    """获取当前请求的 trace_id"""
    return _request_ctx.get().trace_id


def get_user_id() -> Optional[str]:
    """获取当前请求的 user_id"""
    return _request_ctx.get().user_id


def set_request_id(request_id: Optional[str] = None) -> str:
    """
    设置当前请求的 request_id
    如果没有提供，则自动生成一个新的短 UUID
    """
    ctx = _request_ctx.get()
    if request_id is None:
        request_id = str(uuid.uuid4())[:8]
    
    new_ctx = RequestContext(
        request_id=request_id,
        trace_id=ctx.trace_id,
        user_id=ctx.user_id,
        device_id=ctx.device_id,
        endpoint=ctx.endpoint,
        method=ctx.method,
        extra=ctx.extra
    )
    _request_ctx.set(new_ctx)
    return request_id


def init_context(
    request_id: Optional[str] = None,
    trace_id: Optional[str] = None,
    user_id: Optional[str] = None,
    device_id: Optional[str] = None,
    endpoint: Optional[str] = None,
    method: Optional[str] = None,
) -> RequestContext:
    """
    初始化请求上下文
    
    Args:
        request_id: 短请求ID（8位），用于日志显示
        trace_id: 完整追踪ID（UUID），用于分布式追踪
        user_id: 用户ID
        device_id: 设备ID
        endpoint: API端点
        method: HTTP方法
    """
    if request_id is None:
        request_id = str(uuid.uuid4())[:8]
    if trace_id is None:
        trace_id = str(uuid.uuid4())
    
    ctx = RequestContext(
        request_id=request_id,
        trace_id=trace_id,
        user_id=user_id,
        device_id=device_id,
        endpoint=endpoint,
        method=method,
    )
    _request_ctx.set(ctx)
    return ctx


def set_user_id(user_id: str) -> None:
    """设置当前请求的用户ID（在认证后调用）"""
    ctx = _request_ctx.get()
    new_ctx = RequestContext(
        request_id=ctx.request_id,
        trace_id=ctx.trace_id,
        user_id=user_id,
        device_id=ctx.device_id,
        endpoint=ctx.endpoint,
        method=ctx.method,
        extra=ctx.extra
    )
    _request_ctx.set(new_ctx)


def add_context_extra(key: str, value: Any) -> None:
    """添加额外的上下文信息"""
    ctx = _request_ctx.get()
    new_extra = {**ctx.extra, key: value}
    new_ctx = RequestContext(
        request_id=ctx.request_id,
        trace_id=ctx.trace_id,
        user_id=ctx.user_id,
        device_id=ctx.device_id,
        endpoint=ctx.endpoint,
        method=ctx.method,
        extra=new_extra
    )
    _request_ctx.set(new_ctx)


def clear_request_id() -> None:
    """清除当前请求上下文"""
    _request_ctx.set(RequestContext())


def clear_context() -> None:
    """清除当前请求上下文（别名）"""
    clear_request_id()


def request_id_filter(record: dict) -> bool:
    """
    Loguru filter，将请求上下文注入到日志记录中
    """
    ctx = _request_ctx.get()
    record["extra"]["request_id"] = ctx.request_id
    record["extra"]["trace_id"] = ctx.trace_id
    record["extra"]["user_id"] = ctx.user_id or "-"
    record["extra"]["endpoint"] = ctx.endpoint or "-"
    return True


def get_context_dict() -> Dict[str, Any]:
    """获取上下文的字典形式，用于日志输出"""
    ctx = _request_ctx.get()
    return {
        "request_id": ctx.request_id,
        "trace_id": ctx.trace_id,
        "user_id": ctx.user_id,
        "device_id": ctx.device_id,
        "endpoint": ctx.endpoint,
        "method": ctx.method,
        **ctx.extra
    }
