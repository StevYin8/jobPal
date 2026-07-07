"""Redeem code routes."""
import json
import random
import string
from datetime import datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from loguru import logger
from pydantic import BaseModel, Field
from sqlalchemy import or_
from sqlalchemy.orm import Session

from app.api.dependencies import get_db
from app.api.routes.auth import get_current_user_from_token
from app.api.routes.payment import PRODUCTS, recompute_user_membership, update_user_pro_status
from app.config import get_settings
from app.models.membership_entitlement import MembershipEntitlement
from app.models.redeem_code import RedeemCode, RedeemCodeRedemption

router = APIRouter(tags=["RedeemCode"])
settings = get_settings()

EXTRA_REDEEM_REWARDS = {
    "weekly": {"id": "weekly", "name": "周会员", "duration_days": 7},
    "half_month": {"id": "half_month", "name": "半月会员", "duration_days": 15},
}
REDEEM_REWARD_PRODUCTS = {**EXTRA_REDEEM_REWARDS, **PRODUCTS}
VALID_REWARD_TYPES = set(REDEEM_REWARD_PRODUCTS.keys())
VALID_CODE_STATUSES = {"unused", "redeemed", "expired", "revoked"}
VALID_RESULT_STATUSES = {"success", "duplicate", "rejected", "expired", "invalid", "failed"}
CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
DEFAULT_CODE_PREFIX = "JP"
DEFAULT_CODE_SUFFIX_LENGTH = 8
MAX_BATCH_GENERATE_QUANTITY = 1000


class RedeemCodeRequest(BaseModel):
    code: str = Field(..., min_length=4, max_length=64)
    platform: Optional[str] = Field(default="ios")
    device_id: Optional[str] = Field(default=None, max_length=128)
    idempotency_key: Optional[str] = Field(default=None, max_length=128)


class RedeemCodeResponse(BaseModel):
    success: bool
    message: str
    reward_type: Optional[str] = None
    is_pro: bool
    pro_type: Optional[str] = None
    pro_expire_at: Optional[datetime] = None


class CreateRedeemCodesRequest(BaseModel):
    reward_type: str = Field(..., description="weekly | half_month | monthly | quarterly | yearly | lifetime")
    quantity: Optional[int] = Field(default=None, ge=1, le=MAX_BATCH_GENERATE_QUANTITY)
    codes: Optional[list[str]] = Field(default=None, min_length=1, max_length=500)
    batch_no: Optional[str] = None
    channel: Optional[str] = None
    expires_at: Optional[datetime] = None
    assigned_user_id: Optional[int] = None
    remark: Optional[str] = None
    created_by: Optional[str] = None


class CreateRedeemCodeItem(BaseModel):
    id: int
    code_text: str
    status: str
    expires_at: Optional[datetime] = None


class CreateRedeemCodesResponse(BaseModel):
    success: bool
    batch_no: str
    reward_type: str
    quantity: int
    created_count: int
    codes: list[CreateRedeemCodeItem]


class RevokeRedeemCodeRequest(BaseModel):
    code_text: str = Field(..., min_length=4, max_length=64)
    reason: Optional[str] = Field(default=None, max_length=255)


class BasicSuccessResponse(BaseModel):
    success: bool
    message: str


class AdminRedeemCodeItem(BaseModel):
    id: int
    code_text: str
    reward_type: str
    status: str
    batch_no: Optional[str] = None
    channel: Optional[str] = None
    assigned_user_id: Optional[int] = None
    redeemed_by_user_id: Optional[int] = None
    redeemed_at: Optional[datetime] = None
    expires_at: Optional[datetime] = None
    remark: Optional[str] = None
    created_by: Optional[str] = None
    created_at: datetime
    updated_at: datetime


class AdminRedeemCodeListResponse(BaseModel):
    success: bool
    page: int
    page_size: int
    total: int
    items: list[AdminRedeemCodeItem]


class AdminRedemptionItem(BaseModel):
    id: int
    redeem_code_id: Optional[int] = None
    code_text: str
    user_id: int
    reward_type: Optional[str] = None
    result_status: str
    failure_reason: Optional[str] = None
    membership_before_type: Optional[str] = None
    membership_before_expire_at: Optional[datetime] = None
    membership_after_type: Optional[str] = None
    membership_after_expire_at: Optional[datetime] = None
    device_id: Optional[str] = None
    ip_address: Optional[str] = None
    platform: Optional[str] = None
    idempotency_key: Optional[str] = None
    created_at: datetime


class AdminRedemptionListResponse(BaseModel):
    success: bool
    page: int
    page_size: int
    total: int
    items: list[AdminRedemptionItem]


def normalize_code_text(raw_code: str) -> str:
    normalized = "".join((raw_code or "").strip().upper().split())
    return normalized


def serialize_datetime(value: Optional[datetime]) -> Optional[str]:
    return value.isoformat() if value else None


def is_lifetime_user(user) -> bool:
    return user.pro_type == "lifetime" and user.is_pro


def ensure_admin_access(req: Request):
    """
    Validate admin access for redeem-code management APIs.

    Expected deployment pattern:
    - Production: configure a strong private ADMIN_API_TOKEN
    - Test/Staging: configure a shared ADMIN_API_TOKEN for QA usage

    Supported headers:
    - Authorization: Bearer <ADMIN_API_TOKEN>
    - X-Admin-Token: <ADMIN_API_TOKEN>
    """
    configured_token = (settings.admin_api_token or "").strip()
    if not configured_token:
        raise HTTPException(status_code=503, detail="管理员接口未配置 admin_api_token")

    authorization = req.headers.get("Authorization", "")
    x_admin_token = req.headers.get("X-Admin-Token", "")
    bearer_token = authorization.replace("Bearer ", "", 1).strip() if authorization.startswith("Bearer ") else ""

    if bearer_token == configured_token or x_admin_token == configured_token:
        return

    raise HTTPException(status_code=401, detail="管理员认证失败")


def write_redemption_log(
    db: Session,
    *,
    redeem_code_id: Optional[int],
    user_id: int,
    input_code_text: str,
    reward_type: Optional[str],
    membership_before_type: Optional[str],
    membership_before_expire_at: Optional[datetime],
    membership_after_type: Optional[str],
    membership_after_expire_at: Optional[datetime],
    device_id: Optional[str],
    ip_address: Optional[str],
    platform: Optional[str],
    idempotency_key: Optional[str],
    result_status: str,
    failure_reason: Optional[str] = None,
):
    record = RedeemCodeRedemption(
        redeem_code_id=redeem_code_id,
        user_id=user_id,
        input_code_text=input_code_text,
        reward_type=reward_type,
        membership_before_type=membership_before_type,
        membership_before_expire_at=membership_before_expire_at,
        membership_after_type=membership_after_type,
        membership_after_expire_at=membership_after_expire_at,
        device_id=device_id,
        ip_address=ip_address,
        platform=platform,
        idempotency_key=idempotency_key,
        result_status=result_status,
        failure_reason=failure_reason,
    )
    db.add(record)
    return record


def generate_batch_no(now: Optional[datetime] = None) -> str:
    ts = (now or datetime.utcnow()).strftime("%Y%m%d%H%M%S")
    suffix = "".join(random.choices(string.digits, k=4))
    return f"RC-{ts}-{suffix}"


def generate_unique_code(existing_codes: set[str]) -> str:
    while True:
        suffix = "".join(random.choices(CODE_ALPHABET, k=DEFAULT_CODE_SUFFIX_LENGTH))
        code = f"{DEFAULT_CODE_PREFIX}{suffix}"
        if code not in existing_codes:
            existing_codes.add(code)
            return code


def ensure_valid_reward_type(reward_type: str) -> str:
    normalized = (reward_type or "").strip().lower()
    if normalized not in VALID_REWARD_TYPES:
        raise HTTPException(status_code=400, detail="reward_type 无效")
    return normalized


def get_redeem_reward_duration_days(reward_type: str) -> Optional[int]:
    reward = REDEEM_REWARD_PRODUCTS.get(reward_type)
    return None if not reward else reward.get("duration_days")


def create_custom_redeem_bonus_entitlement(
    db: Session,
    *,
    user,
    reward_type: str,
    redeem_code: RedeemCode,
    granted_at: datetime,
    meta: dict,
) -> MembershipEntitlement:
    duration_days = get_redeem_reward_duration_days(reward_type)
    if not duration_days:
        raise HTTPException(status_code=400, detail="reward_type 无效")
    record = MembershipEntitlement(
        user_id=user.id,
        source="redeem",
        kind="bonus",
        product_id=reward_type,
        status="active",
        start_at=granted_at,
        end_at=granted_at + timedelta(days=duration_days),
        duration_days=duration_days,
        source_ref_type="redeem_code",
        source_ref_id=str(redeem_code.id),
        meta_json=json.dumps(meta, ensure_ascii=False),
        created_at=granted_at,
        updated_at=granted_at,
    )
    db.add(record)
    db.flush()
    return record


def ensure_valid_future_expiration(expires_at: Optional[datetime]):
    if expires_at and expires_at <= datetime.utcnow():
        raise HTTPException(status_code=400, detail="expires_at 不能早于当前时间")


def sync_expired_status_if_needed(code: RedeemCode, now: Optional[datetime] = None) -> bool:
    current_time = now or datetime.utcnow()
    if code.status == "unused" and code.expires_at and code.expires_at <= current_time:
        code.status = "expired"
        code.updated_at = current_time
        return True
    return False


@router.post("/redeem-code/redeem", response_model=RedeemCodeResponse)
async def redeem_code(
    payload: RedeemCodeRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    code_text = normalize_code_text(payload.code)
    if not code_text:
        raise HTTPException(status_code=400, detail="兑换码不能为空")

    client_ip = req.client.host if req.client else None
    before_type = user.pro_type
    before_expire_at = user.pro_expire_at

    if payload.idempotency_key:
        previous = (
            db.query(RedeemCodeRedemption)
            .filter(
                RedeemCodeRedemption.user_id == user.id,
                RedeemCodeRedemption.input_code_text == code_text,
                RedeemCodeRedemption.idempotency_key == payload.idempotency_key,
                RedeemCodeRedemption.result_status == "success",
            )
            .order_by(RedeemCodeRedemption.id.desc())
            .first()
        )
        if previous:
            return RedeemCodeResponse(
                success=True,
                message="兑换成功",
                reward_type=previous.reward_type,
                is_pro=user.is_pro,
                pro_type=previous.membership_after_type or user.pro_type,
                pro_expire_at=previous.membership_after_expire_at or user.pro_expire_at,
            )

    redeem_code = (
        db.query(RedeemCode)
        .filter(RedeemCode.code_text == code_text)
        .with_for_update()
        .first()
    )

    if not redeem_code:
        write_redemption_log(
            db,
            redeem_code_id=None,
            user_id=user.id,
            input_code_text=code_text,
            reward_type=None,
            membership_before_type=before_type,
            membership_before_expire_at=before_expire_at,
            membership_after_type=user.pro_type,
            membership_after_expire_at=user.pro_expire_at,
            device_id=payload.device_id,
            ip_address=client_ip,
            platform=payload.platform,
            idempotency_key=payload.idempotency_key,
            result_status="invalid",
            failure_reason="code_not_found",
        )
        db.commit()
        raise HTTPException(status_code=400, detail="兑换码不存在")

    now = datetime.utcnow()
    sync_expired_status_if_needed(redeem_code, now)

    if redeem_code.status == "redeemed":
        write_redemption_log(
            db,
            redeem_code_id=redeem_code.id,
            user_id=user.id,
            input_code_text=code_text,
            reward_type=redeem_code.reward_type,
            membership_before_type=before_type,
            membership_before_expire_at=before_expire_at,
            membership_after_type=user.pro_type,
            membership_after_expire_at=user.pro_expire_at,
            device_id=payload.device_id,
            ip_address=client_ip,
            platform=payload.platform,
            idempotency_key=payload.idempotency_key,
            result_status="duplicate",
            failure_reason="code_already_redeemed",
        )
        db.commit()
        raise HTTPException(status_code=400, detail="兑换码已使用")

    if redeem_code.status == "revoked":
        write_redemption_log(
            db,
            redeem_code_id=redeem_code.id,
            user_id=user.id,
            input_code_text=code_text,
            reward_type=redeem_code.reward_type,
            membership_before_type=before_type,
            membership_before_expire_at=before_expire_at,
            membership_after_type=user.pro_type,
            membership_after_expire_at=user.pro_expire_at,
            device_id=payload.device_id,
            ip_address=client_ip,
            platform=payload.platform,
            idempotency_key=payload.idempotency_key,
            result_status="rejected",
            failure_reason="code_revoked",
        )
        db.commit()
        raise HTTPException(status_code=400, detail="兑换码已作废")

    if redeem_code.status == "expired":
        write_redemption_log(
            db,
            redeem_code_id=redeem_code.id,
            user_id=user.id,
            input_code_text=code_text,
            reward_type=redeem_code.reward_type,
            membership_before_type=before_type,
            membership_before_expire_at=before_expire_at,
            membership_after_type=user.pro_type,
            membership_after_expire_at=user.pro_expire_at,
            device_id=payload.device_id,
            ip_address=client_ip,
            platform=payload.platform,
            idempotency_key=payload.idempotency_key,
            result_status="expired",
            failure_reason="code_expired",
        )
        db.commit()
        raise HTTPException(status_code=400, detail="兑换码已过期")

    if redeem_code.assigned_user_id and redeem_code.assigned_user_id != user.id:
        write_redemption_log(
            db,
            redeem_code_id=redeem_code.id,
            user_id=user.id,
            input_code_text=code_text,
            reward_type=redeem_code.reward_type,
            membership_before_type=before_type,
            membership_before_expire_at=before_expire_at,
            membership_after_type=user.pro_type,
            membership_after_expire_at=user.pro_expire_at,
            device_id=payload.device_id,
            ip_address=client_ip,
            platform=payload.platform,
            idempotency_key=payload.idempotency_key,
            result_status="rejected",
            failure_reason="assigned_user_mismatch",
        )
        db.commit()
        raise HTTPException(status_code=400, detail="该兑换码仅限指定账号使用")

    redeem_meta = {
        "redeem_code_id": redeem_code.id,
        "code_text": redeem_code.code_text,
        "platform": payload.platform,
        "channel": redeem_code.channel,
    }

    if redeem_code.reward_type == "lifetime":
        update_user_pro_status(
            user,
            "lifetime",
            db=db,
            source="redeem",
            source_ref_type="redeem_code",
            source_ref_id=str(redeem_code.id),
            start_at=now,
            meta=redeem_meta,
        )
    else:
        if is_lifetime_user(user):
            write_redemption_log(
                db,
                redeem_code_id=redeem_code.id,
                user_id=user.id,
                input_code_text=code_text,
                reward_type=redeem_code.reward_type,
                membership_before_type=before_type,
                membership_before_expire_at=before_expire_at,
                membership_after_type=user.pro_type,
                membership_after_expire_at=user.pro_expire_at,
                device_id=payload.device_id,
                ip_address=client_ip,
                platform=payload.platform,
                idempotency_key=payload.idempotency_key,
                result_status="rejected",
                failure_reason="lifetime_user_cannot_redeem_term_code",
            )
            db.commit()
            raise HTTPException(status_code=400, detail="当前账号已是终身会员，无需重复兑换")
        if redeem_code.reward_type in PRODUCTS:
            update_user_pro_status(
                user,
                redeem_code.reward_type,
                db=db,
                source="redeem",
                source_ref_type="redeem_code",
                source_ref_id=str(redeem_code.id),
                start_at=now,
                meta=redeem_meta,
            )
        else:
            create_custom_redeem_bonus_entitlement(
                db,
                user=user,
                reward_type=redeem_code.reward_type,
                redeem_code=redeem_code,
                granted_at=now,
                meta=redeem_meta,
            )

    recompute_user_membership(db, user, now)

    redeem_code.status = "redeemed"
    redeem_code.redeemed_by_user_id = user.id
    redeem_code.redeemed_at = now
    redeem_code.updated_at = now

    write_redemption_log(
        db,
        redeem_code_id=redeem_code.id,
        user_id=user.id,
        input_code_text=code_text,
        reward_type=redeem_code.reward_type,
        membership_before_type=before_type,
        membership_before_expire_at=before_expire_at,
        membership_after_type=user.pro_type,
        membership_after_expire_at=user.pro_expire_at,
        device_id=payload.device_id,
        ip_address=client_ip,
        platform=payload.platform,
        idempotency_key=payload.idempotency_key,
        result_status="success",
    )

    db.commit()
    db.refresh(user)
    db.refresh(redeem_code)

    logger.info(
        "[REDEEM_CODE] success | user_id={} | code={} | reward_type={} | pro_type={} | expire_at={}",
        user.id,
        code_text,
        redeem_code.reward_type,
        user.pro_type,
        serialize_datetime(user.pro_expire_at),
    )

    return RedeemCodeResponse(
        success=True,
        message="兑换成功",
        reward_type=redeem_code.reward_type,
        is_pro=user.is_pro,
        pro_type=user.pro_type,
        pro_expire_at=user.pro_expire_at,
    )


@router.post("/admin/redeem-codes/generate", response_model=CreateRedeemCodesResponse)
async def generate_redeem_codes(
    payload: CreateRedeemCodesRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    ensure_admin_access(req)

    reward_type = ensure_valid_reward_type(payload.reward_type)
    ensure_valid_future_expiration(payload.expires_at)

    batch_no = (payload.batch_no or "").strip() or generate_batch_no()
    now = datetime.utcnow()
    normalized_codes: list[str] = []

    if payload.codes:
        for raw_code in payload.codes:
            code_text = normalize_code_text(raw_code)
            if not code_text:
                raise HTTPException(status_code=400, detail="存在空兑换码")
            normalized_codes.append(code_text)

        if len(set(normalized_codes)) != len(normalized_codes):
            raise HTTPException(status_code=400, detail="请求内包含重复兑换码")
    else:
        quantity = payload.quantity or 0
        if quantity <= 0:
            raise HTTPException(status_code=400, detail="quantity 超出允许范围")

        existing_codes = set()
        while len(normalized_codes) < quantity:
            normalized_codes.append(generate_unique_code(existing_codes))

    existing_code_rows = (
        db.query(RedeemCode.code_text)
        .filter(RedeemCode.code_text.in_(normalized_codes))
        .all()
    )
    existing_codes_in_db = {row[0] for row in existing_code_rows}
    if existing_codes_in_db:
        duplicated = ", ".join(sorted(existing_codes_in_db)[:10])
        raise HTTPException(status_code=400, detail=f"兑换码已存在: {duplicated}")

    created_items: list[CreateRedeemCodeItem] = []
    creator = (payload.created_by or "admin").strip() or "admin"

    for code_text in normalized_codes:
        record = RedeemCode(
            code_text=code_text,
            reward_type=reward_type,
            status="unused",
            batch_no=batch_no,
            channel=payload.channel,
            assigned_user_id=payload.assigned_user_id,
            expires_at=payload.expires_at,
            remark=payload.remark,
            meta_json=json.dumps({"source": "admin_generate"}, ensure_ascii=False),
            created_by=creator,
            created_at=now,
            updated_at=now,
        )
        db.add(record)
        db.flush()
        created_items.append(
            CreateRedeemCodeItem(
                id=record.id,
                code_text=record.code_text,
                status=record.status,
                expires_at=record.expires_at,
            )
        )

    db.commit()

    logger.info(
        "[REDEEM_CODE][ADMIN_GENERATE] created_count={} | reward_type={} | batch_no={}",
        len(created_items),
        reward_type,
        batch_no,
    )

    return CreateRedeemCodesResponse(
        success=True,
        batch_no=batch_no,
        reward_type=reward_type,
        quantity=len(created_items),
        created_count=len(created_items),
        codes=created_items,
    )


@router.post("/redeem-code/admin/create", response_model=CreateRedeemCodesResponse)
async def create_redeem_codes_backward_compatible(
    payload: CreateRedeemCodesRequest,
    req: Request,
    db: Session = Depends(get_db)
):
    return await generate_redeem_codes(payload=payload, req=req, db=db)


@router.get("/admin/redeem-codes", response_model=AdminRedeemCodeListResponse)
async def list_redeem_codes(
    req: Request,
    batch_no: Optional[str] = Query(default=None),
    status: Optional[str] = Query(default=None),
    reward_type: Optional[str] = Query(default=None),
    channel: Optional[str] = Query(default=None),
    keyword: Optional[str] = Query(default=None),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=20, ge=1, le=100),
    db: Session = Depends(get_db),
):
    ensure_admin_access(req)

    if status and status not in VALID_CODE_STATUSES:
        raise HTTPException(status_code=400, detail="status 无效")
    normalized_reward_type = ensure_valid_reward_type(reward_type) if reward_type else None

    now = datetime.utcnow()
    expired_rows = (
        db.query(RedeemCode)
        .filter(
            RedeemCode.status == "unused",
            RedeemCode.expires_at.isnot(None),
            RedeemCode.expires_at <= now,
        )
        .all()
    )
    expired_changed = False
    for row in expired_rows:
        expired_changed = sync_expired_status_if_needed(row, now) or expired_changed
    if expired_changed:
        db.commit()

    query = db.query(RedeemCode)
    if batch_no:
        query = query.filter(RedeemCode.batch_no == batch_no)
    if status:
        query = query.filter(RedeemCode.status == status)
    if normalized_reward_type:
        query = query.filter(RedeemCode.reward_type == normalized_reward_type)
    if channel:
        query = query.filter(RedeemCode.channel == channel)
    if keyword:
        query = query.filter(RedeemCode.code_text.ilike(f"%{normalize_code_text(keyword)}%"))

    total = query.count()
    items = (
        query.order_by(RedeemCode.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )

    return AdminRedeemCodeListResponse(
        success=True,
        page=page,
        page_size=page_size,
        total=total,
        items=[
            AdminRedeemCodeItem(
                id=item.id,
                code_text=item.code_text,
                reward_type=item.reward_type,
                status=item.status,
                batch_no=item.batch_no,
                channel=item.channel,
                assigned_user_id=item.assigned_user_id,
                redeemed_by_user_id=item.redeemed_by_user_id,
                redeemed_at=item.redeemed_at,
                expires_at=item.expires_at,
                remark=item.remark,
                created_by=item.created_by,
                created_at=item.created_at,
                updated_at=item.updated_at,
            )
            for item in items
        ],
    )


@router.post("/admin/redeem-codes/revoke", response_model=BasicSuccessResponse)
async def revoke_redeem_code(
    payload: RevokeRedeemCodeRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    ensure_admin_access(req)

    code_text = normalize_code_text(payload.code_text)
    if not code_text:
        raise HTTPException(status_code=400, detail="兑换码不能为空")

    record = (
        db.query(RedeemCode)
        .filter(RedeemCode.code_text == code_text)
        .with_for_update()
        .first()
    )
    if not record:
        raise HTTPException(status_code=404, detail="兑换码不存在")

    now = datetime.utcnow()
    sync_expired_status_if_needed(record, now)

    if record.status == "redeemed":
        db.commit()
        raise HTTPException(status_code=400, detail="兑换码已被使用，不能作废")
    if record.status == "revoked":
        db.commit()
        raise HTTPException(status_code=400, detail="兑换码已作废")
    if record.status == "expired":
        db.commit()
        raise HTTPException(status_code=400, detail="兑换码已过期")

    record.status = "revoked"
    record.updated_at = now
    if payload.reason:
        reason_text = payload.reason.strip()
        if reason_text:
            existing_meta = {}
            if record.meta_json:
                try:
                    existing_meta = json.loads(record.meta_json)
                except json.JSONDecodeError:
                    existing_meta = {"raw_meta": record.meta_json}
            existing_meta["revoke_reason"] = reason_text
            record.meta_json = json.dumps(existing_meta, ensure_ascii=False)

    db.commit()

    logger.info("[REDEEM_CODE][ADMIN_REVOKE] code={} | reason={}", code_text, payload.reason)

    return BasicSuccessResponse(success=True, message="兑换码已作废")


@router.get("/admin/redeem-codes/redemptions", response_model=AdminRedemptionListResponse)
async def list_redemptions(
    req: Request,
    batch_no: Optional[str] = Query(default=None),
    user_id: Optional[int] = Query(default=None),
    code_text: Optional[str] = Query(default=None),
    result_status: Optional[str] = Query(default=None),
    start_time: Optional[datetime] = Query(default=None),
    end_time: Optional[datetime] = Query(default=None),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=20, ge=1, le=100),
    db: Session = Depends(get_db),
):
    ensure_admin_access(req)

    if result_status and result_status not in VALID_RESULT_STATUSES:
        raise HTTPException(status_code=400, detail="result_status 无效")
    if start_time and end_time and start_time > end_time:
        raise HTTPException(status_code=400, detail="时间范围无效")

    query = db.query(RedeemCodeRedemption, RedeemCode.batch_no).outerjoin(
        RedeemCode,
        RedeemCode.id == RedeemCodeRedemption.redeem_code_id,
    )

    if batch_no:
        query = query.filter(RedeemCode.batch_no == batch_no)
    if user_id is not None:
        query = query.filter(RedeemCodeRedemption.user_id == user_id)
    if code_text:
        normalized_code = normalize_code_text(code_text)
        query = query.filter(
            or_(
                RedeemCodeRedemption.input_code_text == normalized_code,
                RedeemCode.code_text == normalized_code,
            )
        )
    if result_status:
        query = query.filter(RedeemCodeRedemption.result_status == result_status)
    if start_time:
        query = query.filter(RedeemCodeRedemption.created_at >= start_time)
    if end_time:
        query = query.filter(RedeemCodeRedemption.created_at <= end_time)

    total = query.count()
    rows = (
        query.order_by(RedeemCodeRedemption.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )

    items = [
        AdminRedemptionItem(
            id=record.id,
            redeem_code_id=record.redeem_code_id,
            code_text=record.input_code_text,
            user_id=record.user_id,
            reward_type=record.reward_type,
            result_status=record.result_status,
            failure_reason=record.failure_reason,
            membership_before_type=record.membership_before_type,
            membership_before_expire_at=record.membership_before_expire_at,
            membership_after_type=record.membership_after_type,
            membership_after_expire_at=record.membership_after_expire_at,
            device_id=record.device_id,
            ip_address=record.ip_address,
            platform=record.platform,
            idempotency_key=record.idempotency_key,
            created_at=record.created_at,
        )
        for record, _batch_no in rows
    ]

    return AdminRedemptionListResponse(
        success=True,
        page=page,
        page_size=page_size,
        total=total,
        items=items,
    )
