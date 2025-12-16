"""
Authentication schemas.
"""
from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime


class SendSmsCodeRequest(BaseModel):
    """Request to send SMS verification code."""
    phone: str = Field(..., min_length=11, max_length=11, pattern=r"^1[3-9]\d{9}$", description="手机号")


class SendSmsCodeResponse(BaseModel):
    """Response after sending SMS code."""
    success: bool
    message: str
    expires_in: int = Field(default=300, description="验证码有效期（秒）")


class VerifySmsCodeRequest(BaseModel):
    """Request to verify SMS code and login."""
    phone: str = Field(..., min_length=11, max_length=11, pattern=r"^1[3-9]\d{9}$", description="手机号")
    code: str = Field(..., min_length=6, max_length=6, description="验证码")
    platform: Optional[str] = Field(None, description="登录平台: ios, harmony")
    app_version: Optional[str] = Field(None, description="App版本号")


class LoginResponse(BaseModel):
    """Response after successful login."""
    success: bool
    message: str
    user_id: int
    anonymous_id: str
    phone: str
    nickname: Optional[str] = None
    is_pro: bool = False
    token: str = Field(..., description="JWT access token")


class UserProfileResponse(BaseModel):
    """User profile response."""
    user_id: int
    anonymous_id: str
    phone: Optional[str] = None
    phone_verified: bool = False
    nickname: Optional[str] = None
    avatar_url: Optional[str] = None
    email: Optional[str] = None
    job_intention: Optional[str] = None
    is_pro: bool = False
    pro_type: Optional[str] = None
    pro_expire_at: Optional[datetime] = None
    created_at: datetime


class UpdateProfileRequest(BaseModel):
    """Request to update user profile."""
    nickname: Optional[str] = Field(None, max_length=64, description="昵称")
    avatar_url: Optional[str] = Field(None, max_length=512, description="头像URL")
    email: Optional[str] = Field(None, max_length=128, description="邮箱")
    job_intention: Optional[str] = Field(None, max_length=128, description="求职意向")


class BindPhoneRequest(BaseModel):
    """Request to bind phone number."""
    phone: str = Field(..., min_length=11, max_length=11, pattern=r"^1[3-9]\d{9}$", description="手机号")
    code: str = Field(..., min_length=6, max_length=6, description="验证码")


class HuaweiLoginRequest(BaseModel):
    """Request for Huawei Account login."""
    authorization_code: Optional[str] = Field(None, description="华为授权码")
    open_id: str = Field(..., description="华为OpenID")
    union_id: Optional[str] = Field(None, description="华为UnionID")
    platform: Optional[str] = Field(None, description="登录平台: harmony")
    app_version: Optional[str] = Field(None, description="App版本号")
