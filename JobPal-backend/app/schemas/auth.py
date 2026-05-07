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


class SendEmailCodeRequest(BaseModel):
    """Request to send email verification code."""
    email: str = Field(..., max_length=128, description="邮箱")


class SendEmailCodeResponse(BaseModel):
    """Response after sending email code."""
    success: bool
    message: str
    expires_in: int = Field(default=600, description="验证码有效期（秒）")


class VerifySmsCodeRequest(BaseModel):
    """Request to verify SMS code and login."""
    phone: str = Field(..., min_length=11, max_length=11, pattern=r"^1[3-9]\d{9}$", description="手机号")
    code: str = Field(..., min_length=6, max_length=6, description="验证码")
    platform: Optional[str] = Field(None, description="登录平台: ios, harmony")
    app_version: Optional[str] = Field(None, description="App版本号")


class VerifyEmailCodeRequest(BaseModel):
    """Request to verify email code for binding."""
    email: str = Field(..., max_length=128, description="邮箱")
    code: str = Field(..., min_length=6, max_length=6, description="验证码")


class LoginResponse(BaseModel):
    """Response after successful login."""
    success: bool
    message: str
    user_id: int
    anonymous_id: str
    phone: str
    nickname: Optional[str] = None
    email: Optional[str] = None
    job_intention: Optional[str] = None
    job_intention_detail: Optional['JobIntentionDetail'] = None
    ai_consent: bool = False
    ai_consent_date: Optional[datetime] = None
    is_pro: bool = False
    pro_type: Optional[str] = None
    pro_expire_at: Optional[datetime] = None
    token: str = Field(..., description="JWT access token")


class JobIntentionDetail(BaseModel):
    """求职意向详情"""
    job_type: Optional[str] = Field(None, description="求职类型: full_time, part_time, internship, freelance")
    work_cities: Optional[list[str]] = Field(None, description="工作城市列表")
    position: Optional[str] = Field(None, description="期望职位")
    salary_min: Optional[int] = Field(None, description="最低薪资(K)")
    salary_max: Optional[int] = Field(None, description="最高薪资(K)")
    custom_salary: Optional[str] = Field(None, description="自定义薪资")
    industry: Optional[str] = Field(None, description="期望行业")
    custom_industry: Optional[str] = Field(None, description="自定义行业")
    industries: Optional[list[str]] = Field(None, description="期望行业列表")


class ResumeLibraryItem(BaseModel):
    """账号级简历资料项。"""
    id: str = Field(..., description="客户端UUID")
    name: str = Field(..., description="简历名称")
    file_type: Optional[str] = Field(None, description="文件类型")
    file_size: Optional[str] = Field(None, description="文件大小")
    file_name: Optional[str] = Field(None, description="文件名")
    file_content_base64: Optional[str] = Field(None, description="文件内容 Base64")
    is_default: bool = Field(False, description="是否默认简历")
    last_updated: Optional[datetime] = Field(None, description="简历更新时间")
    created_at: Optional[datetime] = Field(None, description="创建时间")
    updated_at: Optional[datetime] = Field(None, description="更新时间")


class ResumeLibraryPayload(BaseModel):
    """账号级简历库。"""
    resumes: list[ResumeLibraryItem] = Field(default_factory=list, description="简历列表")


class UpdateJobIntentionRequest(BaseModel):
    """Request to update job intention via token auth."""
    job_type: Optional[str] = Field(None, description="求职类型: full_time, part_time, internship, freelance")
    work_cities: Optional[list[str]] = Field(None, description="工作城市列表")
    position: Optional[str] = Field(None, description="期望职位")
    salary_min: Optional[int] = Field(None, description="最低薪资(K)")
    salary_max: Optional[int] = Field(None, description="最高薪资(K)")
    industries: Optional[list[str]] = Field(None, description="期望行业列表")


class UserProfileResponse(BaseModel):
    """User profile response."""
    user_id: int
    anonymous_id: str
    phone: Optional[str] = None
    phone_verified: bool = False
    nickname: Optional[str] = None
    avatar_url: Optional[str] = None
    email: Optional[str] = None
    email_verified: bool = False
    job_intention: Optional[str] = None
    job_intention_detail: Optional[JobIntentionDetail] = None
    ai_consent: bool = False
    ai_consent_date: Optional[datetime] = None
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
    job_intention_detail: Optional[JobIntentionDetail] = Field(None, description="求职意向详情")
    resume_library: Optional[ResumeLibraryPayload] = Field(None, description="账号级简历库")
    ai_consent: Optional[bool] = Field(None, description="AI功能使用同意状态")
    ai_consent_date: Optional[datetime] = Field(None, description="AI功能同意时间")


class BindPhoneRequest(BaseModel):
    """Request to bind phone number."""
    phone: str = Field(..., min_length=11, max_length=11, pattern=r"^1[3-9]\d{9}$", description="手机号")
    code: str = Field(..., min_length=6, max_length=6, description="验证码")


class BindEmailRequest(BaseModel):
    """Request to bind email."""
    email: str = Field(..., max_length=128, description="邮箱")
    code: str = Field(..., min_length=6, max_length=6, description="验证码")


class HuaweiLoginRequest(BaseModel):
    """Request for Huawei Account login."""
    authorization_code: Optional[str] = Field(None, description="华为授权码")
    open_id: str = Field(..., description="华为OpenID")
    union_id: Optional[str] = Field(None, description="华为UnionID")
    anonymous_id: Optional[str] = Field(None, description="匿名用户ID，用于数据迁移")
    platform: Optional[str] = Field(None, description="登录平台: harmony")
    app_version: Optional[str] = Field(None, description="App版本号")


class PhonePasswordLoginRequest(BaseModel):
    """Request for phone + password login."""
    phone: str = Field(..., min_length=11, max_length=11, pattern=r"^(1[3-9]\d{9}|12312341234)$", description="手机号")
    password: str = Field(..., min_length=6, max_length=32, description="密码")
    platform: Optional[str] = Field(None, description="登录平台: ios, harmony")
    app_version: Optional[str] = Field(None, description="App版本号")


class PhonePasswordRegisterRequest(BaseModel):
    """Request for phone + password registration."""
    phone: str = Field(..., min_length=11, max_length=11, pattern=r"^1[3-9]\d{9}$", description="手机号")
    password: str = Field(..., min_length=6, max_length=32, description="密码")
    username: Optional[str] = Field(None, max_length=64, description="用户名（选填）")
    nickname: Optional[str] = Field(None, max_length=64, description="昵称（选填）")
    email: Optional[str] = Field(None, max_length=128, description="邮箱（选填）")
    platform: Optional[str] = Field(None, description="登录平台: ios, harmony")
    app_version: Optional[str] = Field(None, description="App版本号")


class AppleLoginRequest(BaseModel):
    """Request for Apple Sign In."""
    apple_user_id: str = Field(..., description="Apple User ID (unique identifier)")
    identity_token: Optional[str] = Field(None, description="Apple Identity Token (JWT)")
    authorization_code: Optional[str] = Field(None, description="Apple Authorization Code")
    given_name: Optional[str] = Field(None, max_length=64, description="用户名字（仅首次登录时有值）")
    family_name: Optional[str] = Field(None, max_length=64, description="用户姓氏（仅首次登录时有值）")
    email: Optional[str] = Field(None, max_length=128, description="用户邮箱（仅首次登录时有值）")
    platform: Optional[str] = Field(None, description="登录平台: ios")
    app_version: Optional[str] = Field(None, description="App版本号")


# Rebuild models to resolve forward references
LoginResponse.model_rebuild()
UserProfileResponse.model_rebuild()
UpdateProfileRequest.model_rebuild()
