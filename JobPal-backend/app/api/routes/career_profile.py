"""
Career Profile API routes.
"""
import json
import time
import uuid
from datetime import datetime
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session
from loguru import logger

from app.api.dependencies import get_db
from app.models.user import User
from app.schemas.career_profile import (
    CareerProfile,
    CareerProfileResponse,
    UpdateCareerProfileRequest,
)
from app.api.routes.auth import get_current_user_from_token
from app.services.resume_profile_sync import calculate_profile_completeness

router = APIRouter(prefix="/career-profile", tags=["Career Profile"])


def calculate_completeness(profile: CareerProfile) -> int:
    """计算档案完整度（不含求职意向，求职意向已独立管理）"""
    return calculate_profile_completeness(profile)


def _profile_from_user(user: User) -> CareerProfile:
    profile = CareerProfile()
    if user.career_profile_data:
        try:
            profile_dict = json.loads(user.career_profile_data)
            profile = CareerProfile(**profile_dict)
        except (json.JSONDecodeError, Exception) as e:
            logger.warning(f"[CAREER] parse_failed | user_id={user.id} | err={str(e)[:100]}")

    profile.completeness = calculate_completeness(profile)
    profile.updated_at = user.updated_at
    return profile


@router.get("/me", response_model=CareerProfileResponse)
async def get_current_career_profile(
    req: Request,
    db: Session = Depends(get_db),
):
    """获取当前登录用户的职业档案"""
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)
    profile = _profile_from_user(user)
    return CareerProfileResponse(user_id=user.id, profile=profile)


@router.put("/me", response_model=CareerProfileResponse)
async def update_current_career_profile(
    request: UpdateCareerProfileRequest,
    req: Request,
    db: Session = Depends(get_db),
):
    """更新当前登录用户的职业档案"""
    authorization = req.headers.get("Authorization", "")
    user = get_current_user_from_token(authorization, db)

    profile = request.profile
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)

    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()

    if profile.job_preference:
        pref = profile.job_preference
        job_detail = {
            "job_type": pref.job_type,
            "work_cities": pref.work_cities,
            "position": pref.position,
            "salary_min": pref.salary_min,
            "salary_max": pref.salary_max,
            "custom_salary": pref.custom_salary,
            "industries": pref.industries,
        }
        user.job_intention_detail = json.dumps(job_detail, ensure_ascii=False)
        if pref.position:
            user.job_intention = pref.position

    db.commit()
    db.refresh(user)

    return CareerProfileResponse(user_id=user.id, profile=profile)


@router.get("", response_model=CareerProfileResponse)
async def get_career_profile(
    provider_user_id: str,
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """获取用户职业档案"""
    trace_id = uuid.uuid4().hex[:8]
    start = time.perf_counter()
    client_ip = req.client.host if req.client else "unknown"
    safe_id = provider_user_id[:8] + "..." if len(provider_user_id) > 12 else provider_user_id
    
    logger.info(f"[CAREER][GET] start | trace={trace_id} | provider={provider} | id={safe_id} | ip={client_ip}")
    
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        logger.warning(f"[CAREER][GET] not_found | trace={trace_id}")
        raise HTTPException(status_code=404, detail="用户不存在")
    
    profile = _profile_from_user(user)
    
    elapsed_ms = int((time.perf_counter() - start) * 1000)
    logger.info(f"[CAREER][GET] ok | trace={trace_id} | user_id={user.id} | completeness={profile.completeness} | elapsed_ms={elapsed_ms}")
    
    return CareerProfileResponse(user_id=user.id, profile=profile)


@router.put("", response_model=CareerProfileResponse)
async def update_career_profile(
    provider_user_id: str,
    request: UpdateCareerProfileRequest,
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """更新用户职业档案"""
    trace_id = uuid.uuid4().hex[:8]
    start = time.perf_counter()
    client_ip = req.client.host if req.client else "unknown"
    safe_id = provider_user_id[:8] + "..." if len(provider_user_id) > 12 else provider_user_id
    
    logger.info(f"[CAREER][PUT] start | trace={trace_id} | provider={provider} | id={safe_id} | ip={client_ip}")
    
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        logger.warning(f"[CAREER][PUT] not_found | trace={trace_id}")
        raise HTTPException(status_code=404, detail="用户不存在")
    
    # 序列化并保存
    profile = request.profile
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    profile_json = profile.model_dump_json(exclude_none=False)
    user.career_profile_data = profile_json
    user.updated_at = datetime.utcnow()
    
    # 同步部分字段到 User 表（保持兼容）
    if profile.job_preference:
        pref = profile.job_preference
        # 同步到 job_intention_detail
        job_detail = {
            "job_type": pref.job_type,
            "work_cities": pref.work_cities,
            "position": pref.position,
            "salary_min": pref.salary_min,
            "salary_max": pref.salary_max,
            "custom_salary": pref.custom_salary,
            "industries": pref.industries,
        }
        user.job_intention_detail = json.dumps(job_detail, ensure_ascii=False)
        if pref.position:
            user.job_intention = pref.position
    
    db.commit()
    db.refresh(user)
    
    elapsed_ms = int((time.perf_counter() - start) * 1000)
    logger.info(f"[CAREER][PUT] ok | trace={trace_id} | user_id={user.id} | completeness={profile.completeness} | elapsed_ms={elapsed_ms}")
    
    return CareerProfileResponse(user_id=user.id, profile=profile)


@router.patch("/skills")
async def update_skills(
    provider_user_id: str,
    skills: list[dict],
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """快速更新技能列表"""
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    # 获取现有档案
    profile = CareerProfile()
    if user.career_profile_data:
        try:
            profile_dict = json.loads(user.career_profile_data)
            profile = CareerProfile(**profile_dict)
        except:
            pass
    
    # 更新技能
    from app.schemas.career_profile import Skill
    profile.skills = [Skill(**s) for s in skills]
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True, "skills_count": len(skills)}


@router.patch("/education")
async def add_education(
    provider_user_id: str,
    education: dict,
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """添加教育经历"""
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    profile = CareerProfile()
    if user.career_profile_data:
        try:
            profile_dict = json.loads(user.career_profile_data)
            profile = CareerProfile(**profile_dict)
        except:
            pass
    
    from app.schemas.career_profile import Education
    if not profile.educations:
        profile.educations = []
    
    # 生成ID
    if "id" not in education or not education["id"]:
        education["id"] = uuid.uuid4().hex[:12]
    
    profile.educations.append(Education(**education))
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True, "education_id": education["id"]}


@router.patch("/experience")
async def add_experience(
    provider_user_id: str,
    experience: dict,
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """添加工作经历"""
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    profile = CareerProfile()
    if user.career_profile_data:
        try:
            profile_dict = json.loads(user.career_profile_data)
            profile = CareerProfile(**profile_dict)
        except:
            pass
    
    from app.schemas.career_profile import Experience
    if not profile.experiences:
        profile.experiences = []
    
    if "id" not in experience or not experience["id"]:
        experience["id"] = uuid.uuid4().hex[:12]
    
    profile.experiences.append(Experience(**experience))
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True, "experience_id": experience["id"]}


@router.patch("/project")
async def add_project(
    provider_user_id: str,
    project: dict,
    req: Request,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """添加项目经历"""
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    profile = CareerProfile()
    if user.career_profile_data:
        try:
            profile_dict = json.loads(user.career_profile_data)
            profile = CareerProfile(**profile_dict)
        except:
            pass
    
    from app.schemas.career_profile import Project
    if not profile.projects:
        profile.projects = []
    
    if "id" not in project or not project["id"]:
        project["id"] = uuid.uuid4().hex[:12]
    
    profile.projects.append(Project(**project))
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True, "project_id": project["id"]}


@router.delete("/education/{education_id}")
async def delete_education(
    education_id: str,
    provider_user_id: str,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """删除教育经历"""
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    if not user.career_profile_data:
        raise HTTPException(status_code=404, detail="档案不存在")
    
    profile_dict = json.loads(user.career_profile_data)
    profile = CareerProfile(**profile_dict)
    
    if profile.educations:
        profile.educations = [e for e in profile.educations if e.id != education_id]
    
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True}


@router.delete("/experience/{experience_id}")
async def delete_experience(
    experience_id: str,
    provider_user_id: str,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """删除工作经历"""
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    if not user.career_profile_data:
        raise HTTPException(status_code=404, detail="档案不存在")
    
    profile_dict = json.loads(user.career_profile_data)
    profile = CareerProfile(**profile_dict)
    
    if profile.experiences:
        profile.experiences = [e for e in profile.experiences if e.id != experience_id]
    
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True}


@router.delete("/project/{project_id}")
async def delete_project(
    project_id: str,
    provider_user_id: str,
    provider: str = "anonymous",
    db: Session = Depends(get_db)
):
    """删除项目经历"""
    user = db.query(User).filter(
        User.provider == provider,
        User.provider_user_id == provider_user_id
    ).first()
    
    if not user:
        raise HTTPException(status_code=404, detail="用户不存在")
    
    if not user.career_profile_data:
        raise HTTPException(status_code=404, detail="档案不存在")
    
    profile_dict = json.loads(user.career_profile_data)
    profile = CareerProfile(**profile_dict)
    
    if profile.projects:
        profile.projects = [p for p in profile.projects if p.id != project_id]
    
    profile.updated_at = datetime.utcnow()
    profile.completeness = calculate_completeness(profile)
    
    user.career_profile_data = profile.model_dump_json(exclude_none=False)
    user.updated_at = datetime.utcnow()
    db.commit()
    
    return {"success": True}
