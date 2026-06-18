"""
Job Service - CRUD operations and business logic for job listings.
"""
import difflib
import hashlib
import json
import re
from datetime import datetime, timedelta
from typing import Optional, List, Dict, Any, Tuple
from urllib.parse import urlparse, parse_qs, urlencode, urlunparse
from sqlalchemy.orm import Session
from sqlalchemy import func, desc, or_, and_
from loguru import logger

from app.models.job import Job, JobScrapeLog, SearchQueryLog
from app.models.saved_job import SavedJob
from app.schemas.job import JobCreate, JobUpdate, JobSearchParams
from app.services.job_filter_normalizer import (
    normalize_company,
    normalize_education,
    normalize_experience,
)
from app.services.city_extractor import CityExtractor
from app.services.job_quality import (
    complete_job_filter,
    is_complete_job_payload,
    job_payload_quality_reason,
)


# ============================================================
# 城市归一化配置
# ============================================================

# 热门城市列表（默认展示的城市）
HOT_CITIES = [
    "北京", "上海", "广州", "深圳", "杭州",
    "成都", "武汉", "西安", "南京", "苏州",
    "天津", "重庆", "长沙", "东莞", "合肥",
    "青岛", "大连", "厦门", "宁波", "无锡",
]

# 城市别名映射：别名 -> 标准名
CITY_ALIASES = {
    # 英文名
    "beijing": "北京",
    "shanghai": "上海",
    "guangzhou": "广州",
    "shenzhen": "深圳",
    "hangzhou": "杭州",
    "chengdu": "成都",
    "wuhan": "武汉",
    "xian": "西安",
    "xi'an": "西安",
    "nanjing": "南京",
    "suzhou": "苏州",
    "tianjin": "天津",
    "chongqing": "重庆",
    "changsha": "长沙",
    "dongguan": "东莞",
    "hefei": "合肥",
    "qingdao": "青岛",
    "dalian": "大连",
    "xiamen": "厦门",
    "ningbo": "宁波",
    "wuxi": "无锡",
    # 简写
    "上海市": "上海",
    "北京市": "北京",
    "广州市": "广州",
    "深圳市": "深圳",
    "杭州市": "杭州",
}

# 区域分组（用于推荐附近城市）
CITY_REGIONS = {
    "上海": ["苏州", "宁波", "无锡", "南京", "杭州"],
    "北京": ["天津", "石家庄", "济南", "大连", "青岛"],
    "广州": ["深圳", "东莞", "佛山", "珠海", "中山"],
    "深圳": ["广州", "东莞", "惠州", "珠海", "佛山"],
    "杭州": ["上海", "宁波", "苏州", "南京", "无锡"],
    "成都": ["重庆", "西安", "绵阳", "乐山", "德阳"],
    "武汉": ["长沙", "南昌", "合肥", "郑州", "南京"],
    "西安": ["成都", "重庆", "郑州", "太原", "兰州"],
    "南京": ["上海", "苏州", "无锡", "杭州", "合肥"],
    "苏州": ["上海", "无锡", "南京", "杭州", "常州"],
}

COUNTRY_OR_REGION_NAMES = {
    "中国", "美国", "日本", "德国", "英国", "法国", "加拿大", "澳大利亚", "荷兰",
    "阿尔巴尼亚", "阿尔及利亚", "阿富汗", "阿根廷", "阿曼", "阿联酋", "埃及",
    "埃塞俄比亚", "爱尔兰", "爱沙尼亚", "安道尔", "安哥拉", "安提瓜和巴布达",
}

CHINA_PROVINCE_NAMES = {
    "广东", "江苏", "浙江", "山东", "河南", "河北", "湖南", "湖北", "四川", "福建",
    "安徽", "江西", "辽宁", "吉林", "黑龙江", "陕西", "山西", "云南", "贵州",
    "甘肃", "青海", "海南", "台湾", "广西", "宁夏", "新疆", "西藏", "内蒙古",
    "香港特别行政区", "澳门特别行政区",
}

ADDRESS_NOISE_PATTERN = re.compile(
    r"(?:路|街|道|号|弄|栋|幢|楼|层|室|园|园区|大厦|中心|广场|基地|校区|镇|乡|村|"
    r"试验区|开发区|高新区|科技园|产业园|单元|总部|办公室)"
)


def flatten_city_values(value: Any) -> List[str]:
    """Return clean city strings from string/list/JSON-shaped city values."""
    if value is None:
        return []
    if isinstance(value, str):
        text = value.strip()
        if not text:
            return []
        if text.startswith("[") or text.startswith("{"):
            try:
                return flatten_city_values(json.loads(text))
            except (json.JSONDecodeError, TypeError):
                pass
        return [text]
    if isinstance(value, (list, tuple, set)):
        cities: List[str] = []
        for item in value:
            cities.extend(flatten_city_values(item))
        return cities
    return [str(value).strip()] if str(value).strip() else []


def normalize_city(city: Any) -> str:
    """
    将城市名归一化为标准名称
    
    例如:
    - "Shanghai" -> "上海"
    - "上海-静安区" -> "上海"
    - "上海市" -> "上海"
    """
    city_values = flatten_city_values(city)
    if not city_values:
        return ""
    city = city_values[0]
    
    city = city.strip()
    city_lower = city.lower()
    
    # 1. 检查别名映射
    if city_lower in CITY_ALIASES:
        return CITY_ALIASES[city_lower]
    
    # 2. 检查是否包含区分隔符 ("\u5317\u4eac-\u6d77\u6dc0\u533a", "\u4e0a\u6d77-\u9759\u5b89\u533a")
    if "-" in city:
        main_city = city.split("-")[0].strip()
        # 递归归一化主城市
        return normalize_city(main_city)
    
    # 3. 删除常见后缀 ("\u5e02", "\u533a", "\u53bf")
    for suffix in ["市", "区", "县"]:
        if city.endswith(suffix) and len(city) > 2:
            base = city[:-1]
            # 检查去掉后缀后是否是已知城市
            if base in HOT_CITIES:
                return base
    
    # 4. 返回原始值
    return city


def normalize_city_option(city: Any) -> str:
    """Return a displayable city filter option, rejecting addresses and codes."""
    city_values = flatten_city_values(city)
    if not city_values:
        return ""

    raw = city_values[0].strip()
    if not raw:
        return ""

    text = (
        raw.replace("（", "(")
        .replace("）", ")")
        .replace("【", "(")
        .replace("】", ")")
        .strip()
    )
    lowered = text.lower()

    if lowered in CITY_ALIASES:
        return CITY_ALIASES[lowered]

    if text in CityExtractor.INTERNATIONAL_CITIES:
        return CityExtractor.INTERNATIONAL_CITIES[text]
    if lowered in CityExtractor.INTERNATIONAL_CITIES:
        return CityExtractor.INTERNATIONAL_CITIES[lowered]
    if text in CityExtractor.INTERNATIONAL_CITIES.values():
        return text

    stripped = re.sub(r"^(?:中国|中华人民共和国)", "", text).strip()
    stripped = re.sub(
        r"^(?:广东|江苏|浙江|山东|河南|河北|湖南|湖北|四川|福建|安徽|江西|辽宁|吉林|黑龙江|陕西|山西|云南|贵州|甘肃|青海|海南|台湾)省",
        "",
        stripped,
    ).strip()
    stripped = re.sub(r"^(?:广西|宁夏|新疆|西藏|内蒙古)自治区", "", stripped).strip()

    if stripped.endswith("市") and stripped[:-1] in CityExtractor.CHINA_CITIES:
        return stripped[:-1]
    if stripped in CityExtractor.CHINA_CITIES or stripped in HOT_CITIES:
        return stripped

    for landmark, landmark_city in CityExtractor.LANDMARK_TO_CITY.items():
        if landmark in stripped:
            return landmark_city

    # Detail addresses often arrive as "(上海) ...路5000号"; keep the city only.
    for known_city in sorted(CityExtractor.CHINA_CITIES | set(HOT_CITIES), key=len, reverse=True):
        if known_city and known_city in stripped:
            return known_city

    if stripped in COUNTRY_OR_REGION_NAMES or stripped in CHINA_PROVINCE_NAMES:
        return ""
    if stripped.endswith(("省", "自治区")):
        return ""
    if re.fullmatch(r"\d+[A-Za-z]?", stripped):
        return ""
    if re.fullmatch(r"\d+(?:楼|层|室|号)?", stripped):
        return ""
    if ADDRESS_NOISE_PATTERN.search(stripped):
        return ""
    if len(stripped) > 12:
        return ""

    normalized = normalize_city(stripped)
    if normalized in CityExtractor.CHINA_CITIES or normalized in HOT_CITIES:
        return normalized
    if normalized in CityExtractor.INTERNATIONAL_CITIES.values():
        return normalized

    return ""


def get_city_variants(city: str) -> List[str]:
    """
    获取城市的所有变体名称，用于模糊匹配
    
    例如: "上海" -> ["上海", "shanghai", "上海市"]
    """
    if not city:
        return []
    
    # 先归一化
    normalized = normalize_city(city)
    variants = {normalized, city}
    
    # 添加别名变体
    for alias, standard in CITY_ALIASES.items():
        if standard == normalized:
            variants.add(alias)
    
    # 添加"市"后缀变体
    variants.add(f"{normalized}市")
    
    return list(variants)


def get_nearby_cities(city: str) -> List[str]:
    """获取附近城市列表"""
    normalized = normalize_city(city)
    return CITY_REGIONS.get(normalized, [])


class JobService:
    """Service for managing job listings."""
    
    # 在计算 URL 哈希前需要剥离的追踪参数
    # 这些参数不影响职位内容本身，只用于流量追踪
    TRACKING_PARAMS = {
        'track_id', 'trackid', 'tracking_id',
        'utm_source', 'utm_medium', 'utm_campaign', 'utm_term', 'utm_content',
        'spm', 'scm', 'pvid', 'clickid', 'fbclid', 'gclid',
        'share_source', 'shareId', 'share_id',
    }

    SEARCH_TEXT_FIELDS = (
        'title', 'company', 'company_industry', 'company_size', 'description', 'benefits',
        'job_requirements', 'job_responsibilities', 'company_intro', 'experience_required',
        'education_required', 'job_type', 'publisher_name', 'company_address',
    )

    @staticmethod
    def normalize_search_value(value: Optional[str]) -> Optional[str]:
        if not value:
            return None
        normalized = str(value).strip().lower()
        normalized = normalized.replace('（', ' ').replace('）', ' ').replace('(', ' ').replace(')', ' ')
        normalized = normalized.replace('/', ' ').replace('，', ' ').replace(',', ' ')
        normalized = re.sub(r'([a-zA-Z]+)([\u4e00-\u9fa5])', r'\1 \2', normalized)
        normalized = re.sub(r'([\u4e00-\u9fa5])([a-zA-Z]+)', r'\1 \2', normalized)
        normalized = re.sub(r'\s+', ' ', normalized)
        return normalized.strip() or None

    @staticmethod
    def build_search_text(payload: Dict[str, Any]) -> str:
        parts: List[str] = []
        for field in JobService.SEARCH_TEXT_FIELDS:
            value = payload.get(field)
            if not value:
                continue
            if isinstance(value, list):
                parts.extend(str(v).strip() for v in value if v)
            else:
                parts.append(str(value).strip())

        for field in ('tags', 'skills', 'city'):
            value = payload.get(field)
            if isinstance(value, list):
                parts.extend(str(v).strip() for v in value if v)

        text = ' '.join(p for p in parts if p)
        return re.sub(r'\s+', ' ', text).strip()

    @staticmethod
    def calculate_search_quality_score(payload: Dict[str, Any]) -> float:
        score = 0.0
        title_len = len(payload.get('title') or '')
        company_len = len(payload.get('company') or '')
        desc_len = len(payload.get('description') or '')
        req_len = len(payload.get('job_requirements') or '')
        resp_len = len(payload.get('job_responsibilities') or '')
        tag_count = len(payload.get('tags') or []) + len(payload.get('skills') or [])
        city_count = len(payload.get('city') or []) if isinstance(payload.get('city'), list) else 0

        if title_len >= 4:
            score += 12
        if company_len >= 2:
            score += 10
        if desc_len >= 80:
            score += 18
        if desc_len >= 300:
            score += 10
        if req_len >= 40:
            score += 12
        if resp_len >= 40:
            score += 12
        if payload.get('salary_min') and payload.get('salary_max'):
            score += 8
        elif payload.get('salary_raw'):
            score += 4
        if city_count > 0:
            score += 6
        if payload.get('application_url') or payload.get('contact_email') or payload.get('contact_wechat'):
            score += 4
        if tag_count > 0:
            score += min(6, tag_count)

        return round(min(score, 100.0), 2)

    @staticmethod
    def enrich_search_fields(payload: Dict[str, Any]) -> Dict[str, Any]:
        payload = dict(payload)
        payload['title_normalized'] = JobService.normalize_search_value(payload.get('title'))
        payload['company_normalized'] = JobService.normalize_search_value(payload.get('company'))
        payload['search_text'] = JobService.build_search_text(payload)
        payload['search_quality_score'] = JobService.calculate_search_quality_score(payload)
        return payload

    @staticmethod
    def _strip_tracking_params(url: str) -> str:
        """
        去除 URL 中的追踪参数，保留影响内容的核心参数。
        
        例如:
        - https://talent.ele.me/...?positionId=123&track_id=SSPxxx
          -> https://talent.ele.me/...?positionId=123
        """
        try:
            parsed = urlparse(url)
            params = parse_qs(parsed.query, keep_blank_values=True)
            # 移除追踪参数（不区分大小写）
            cleaned = {
                k: v for k, v in params.items()
                if k.lower() not in JobService.TRACKING_PARAMS
            }
            # 排序参数保证一致性
            sorted_query = urlencode(cleaned, doseq=True)
            cleaned_url = urlunparse((
                parsed.scheme, parsed.netloc, parsed.path,
                parsed.params, sorted_query, ''  # 去掉 fragment
            ))
            return cleaned_url
        except Exception:
            return url

    @staticmethod
    def generate_url_hash(url: str) -> str:
        """
        Generate MD5 hash of URL for deduplication.
        
        会先去除 track_id、utm_* 等追踪参数，
        确保同一职位不同追踪链接产生相同的哈希。
        """
        cleaned_url = JobService._strip_tracking_params(url)
        return hashlib.md5(cleaned_url.encode('utf-8')).hexdigest()
    
    @staticmethod
    def create_job(db: Session, job_data: JobCreate) -> Job:
        """
        Create a new job listing.
        If job with same URL exists, update it instead.
        
        Returns:
            Job: Created or updated job object
        """
        url_hash = JobService.generate_url_hash(job_data.url)
        
        payload = JobService.enrich_search_fields(job_data.model_dump())
        if not is_complete_job_payload(payload):
            reason = job_payload_quality_reason(payload)
            logger.info(f"Skipping incomplete job: {job_data.title} @ {job_data.company} ({reason})")
            raise ValueError(f"incomplete_job:{reason}")

        # Check if job already exists
        existing_job = db.query(Job).filter(Job.url_hash == url_hash).first()
        
        if existing_job:
            logger.debug(f"Updating existing job: {job_data.title} @ {job_data.company}")
            for key, value in payload.items():
                if key != 'url':
                    setattr(existing_job, key, value)
            existing_job.is_active = True
            existing_job.inactive_reason = None
            existing_job.link_check_status = "unchecked"
            existing_job.link_check_reason = None
            existing_job.link_checked_at = None
            existing_job.last_scraped_at = datetime.utcnow()
            db.commit()
            db.refresh(existing_job)
            return existing_job
        
        logger.info(f"Creating new job: {job_data.title} @ {job_data.company}")
        job = Job(
            **payload,
            url_hash=url_hash,
            link_check_status="unchecked",
            last_scraped_at=datetime.utcnow()
        )
        db.add(job)
        db.commit()
        db.refresh(job)
        return job
    
    @staticmethod
    def bulk_create_jobs(db: Session, jobs_data: List[JobCreate]) -> Dict[str, int]:
        """
        Bulk create/update job listings.
        
        Returns:
            dict: Statistics {new_added, updated, failed}
        """
        stats = {"new_added": 0, "updated": 0, "failed": 0, "skipped_incomplete": 0}
        
        for job_data in jobs_data:
            try:
                url_hash = JobService.generate_url_hash(job_data.url)
                payload = JobService.enrich_search_fields(job_data.model_dump())
                if not is_complete_job_payload(payload):
                    stats["skipped_incomplete"] += 1
                    logger.debug(
                        "Skipping incomplete job: {} @ {} ({})",
                        job_data.title,
                        job_data.company,
                        job_payload_quality_reason(payload),
                    )
                    continue
                existing_job = db.query(Job).filter(Job.url_hash == url_hash).first()
                
                if existing_job:
                    for key, value in payload.items():
                        if key != 'url':
                            setattr(existing_job, key, value)
                    existing_job.is_active = True
                    existing_job.inactive_reason = None
                    existing_job.link_check_status = "unchecked"
                    existing_job.link_check_reason = None
                    existing_job.link_checked_at = None
                    existing_job.last_scraped_at = datetime.utcnow()
                    stats["updated"] += 1
                else:
                    job = Job(
                        **payload,
                        url_hash=url_hash,
                        link_check_status="unchecked",
                        last_scraped_at=datetime.utcnow()
                    )
                    db.add(job)
                    stats["new_added"] += 1
            except Exception as e:
                logger.error(f"Failed to create/update job: {e}")
                stats["failed"] += 1
        
        db.commit()
        logger.info(f"Bulk job operation: {stats}")
        return stats
    
    @staticmethod
    def get_job_by_id(db: Session, job_id: int) -> Optional[Job]:
        """Get a single job by ID."""
        return db.query(Job).filter(Job.id == job_id, complete_job_filter()).first()
    
    @staticmethod
    def get_job_by_url(db: Session, url: str) -> Optional[Job]:
        """Get a job by its original URL."""
        url_hash = JobService.generate_url_hash(url)
        return db.query(Job).filter(Job.url_hash == url_hash).first()
    
    @staticmethod
    def search_jobs(
        db: Session, 
        params: JobSearchParams, 
        exclude_ids: Optional[List[int]] = None,
        min_relevance: Optional[float] = None
    ) -> Dict[str, Any]:
        """
        Search jobs with filters and pagination.
        
        Args:
            db: Database session
            params: Search parameters
            exclude_ids: List of job IDs to exclude (for refresh)
            min_relevance: Minimum relevance score (0-100) when using keyword search
        
        Returns:
            dict: {total, page, page_size, items}
        """
        query = db.query(Job).filter(Job.is_active == True, complete_job_filter())
        
        # Exclude specific job IDs (用于刷新时排除已查看的职位)
        if exclude_ids:
            query = query.filter(~Job.id.in_(exclude_ids))
        
        # Keyword search (title, company, description)
        if params.keyword:
            keyword_pattern = f"%{params.keyword}%"
            query = query.filter(
                or_(
                    Job.title.ilike(keyword_pattern),
                    Job.company.ilike(keyword_pattern),
                    Job.description.ilike(keyword_pattern)
                )
            )
        
        # City filter - 支持数组字段筛选 + 模糊匹配
        # 重要：远程职位（is_remote=True）不受城市限制，应该在城市筛选时也显示
        if params.city:
            from sqlalchemy import cast, String
            
            # 获取城市的所有变体（支持模糊匹配）
            city_variants = get_city_variants(params.city)
            normalized_city = normalize_city(params.city)
            
            # 构建城市匹配条件
            city_conditions = []
            for variant in city_variants:
                # 精确匹配
                city_conditions.append(cast(Job.city, String).ilike(f'%"{variant}"%'))
                # 匹配 "上海-xxx" 格式
                city_conditions.append(cast(Job.city, String).ilike(f'%"{variant}-%'))
            
            query = query.filter(
                or_(
                    *city_conditions,
                    Job.is_remote == True  # 远程职位不受城市限制
                )
            )
        
        # Source filter
        if params.source:
            query = query.filter(Job.source == params.source)
        
        # Salary filter
        if params.salary_min is not None:
            query = query.filter(Job.salary_max >= params.salary_min)
        if params.salary_max is not None:
            query = query.filter(Job.salary_min <= params.salary_max)
        
        # Remote filter
        if params.is_remote is not None:
            query = query.filter(Job.is_remote == params.is_remote)
        
        # Date filter (recent N days)
        # 注意：如果 pub_date 为 NULL，使用 created_at 作为 fallback
        # 这样既能过滤旧数据，又不会排除 pub_date 为空的新爬取数据
        if params.days:
            cutoff_date = datetime.utcnow() - timedelta(days=params.days)
            query = query.filter(
                or_(
                    Job.pub_date >= cutoff_date,
                    and_(Job.pub_date.is_(None), Job.created_at >= cutoff_date)
                )
            )
        
        # Get total count (before pagination)
        total = query.count()
        
        # Apply pagination and ordering
        offset = (params.page - 1) * params.page_size
        items = query.order_by(desc(Job.pub_date)).offset(offset).limit(params.page_size).all()
        
        return {
            "total": total,
            "page": params.page,
            "page_size": params.page_size,
            "items": items
        }
    
    @staticmethod
    def get_jobs_by_source(db: Session, source: str, limit: int = 100) -> List[Job]:
        """Get jobs from a specific source."""
        return db.query(Job).filter(
            Job.source == source,
            Job.is_active == True,
            complete_job_filter()
        ).order_by(desc(Job.pub_date)).limit(limit).all()
    
    @staticmethod
    def update_job(db: Session, job_id: int, job_data: JobUpdate) -> Optional[Job]:
        """Update a job listing."""
        job = db.query(Job).filter(Job.id == job_id).first()
        if not job:
            return None
        
        payload = job_data.model_dump(exclude_unset=True)
        enriched = JobService.enrich_search_fields({
            **{
                'title': job.title,
                'company': job.company,
                'city': job.city,
                'salary_min': job.salary_min,
                'salary_max': job.salary_max,
                'salary_raw': job.salary_raw,
                'description': job.description,
                'benefits': job.benefits,
                'company_intro': job.company_intro,
                'job_requirements': job.job_requirements,
                'job_responsibilities': job.job_responsibilities,
                'company_size': job.company_size,
                'company_industry': job.company_industry,
                'experience_required': job.experience_required,
                'education_required': job.education_required,
                'job_type': job.job_type,
                'tags': job.tags,
                'skills': job.skills,
                'publisher_name': job.publisher_name,
                'company_address': job.company_address,
                'application_url': job.application_url,
                'contact_email': job.contact_email,
                'contact_wechat': job.contact_wechat,
            },
            **payload
        })
        for key, value in {**payload, **{
            'title_normalized': enriched.get('title_normalized'),
            'company_normalized': enriched.get('company_normalized'),
            'search_text': enriched.get('search_text'),
            'search_quality_score': enriched.get('search_quality_score'),
        }}.items():
            setattr(job, key, value)
        
        db.commit()
        db.refresh(job)
        return job
    
    @staticmethod
    def deactivate_job(db: Session, job_id: int) -> bool:
        """Mark a job as inactive (soft delete)."""
        job = db.query(Job).filter(Job.id == job_id).first()
        if not job:
            return False
        job.is_active = False
        db.commit()
        return True
    
    @staticmethod
    def increment_view_count(db: Session, job_id: int) -> None:
        """Increment the view count for a job."""
        db.query(Job).filter(Job.id == job_id).update(
            {Job.view_count: Job.view_count + 1}
        )
        db.commit()
    
    @staticmethod
    def increment_apply_count(db: Session, job_id: int) -> None:
        """Increment the apply count for a job."""
        db.query(Job).filter(Job.id == job_id).update(
            {Job.apply_count: Job.apply_count + 1}
        )
        db.commit()
    
    @staticmethod
    def get_job_stats(db: Session) -> Dict[str, Any]:
        """Get overall job statistics."""
        total_jobs = db.query(func.count(Job.id)).filter(complete_job_filter()).scalar()
        active_jobs = db.query(func.count(Job.id)).filter(Job.is_active == True, complete_job_filter()).scalar()
        remote_jobs = db.query(func.count(Job.id)).filter(
            Job.is_remote == True, Job.is_active == True, complete_job_filter()
        ).scalar()
        
        # Jobs by source
        jobs_by_source = dict(
            db.query(Job.source, func.count(Job.id))
            .filter(Job.is_active == True, complete_job_filter())
            .group_by(Job.source)
            .all()
        )
        
        # Jobs by city (top 10) - city 是 JSON 数组，需要展开统计
        jobs_with_cities = db.query(Job.city).filter(
            Job.is_active == True, 
            Job.city.isnot(None),
            complete_job_filter()
        ).all()
        
        city_counts = {}
        for (city_value,) in jobs_with_cities:
            for city in flatten_city_values(city_value):
                city_key = normalize_city_option(city)
                if city_key:
                    city_counts[city_key] = city_counts.get(city_key, 0) + 1
        
        # 排序取前10
        jobs_by_city = dict(sorted(city_counts.items(), key=lambda x: x[1], reverse=True)[:10])
        
        # Average salaries
        avg_salary = db.query(
            func.avg(Job.salary_min),
            func.avg(Job.salary_max)
        ).filter(
            Job.is_active == True,
            complete_job_filter(),
            Job.salary_min.isnot(None),
            Job.salary_max.isnot(None)
        ).first()
        
        # Last updated
        last_job = db.query(Job).filter(Job.is_active == True, complete_job_filter()).order_by(desc(Job.created_at)).first()
        
        return {
            "total_jobs": total_jobs or 0,
            "active_jobs": active_jobs or 0,
            "jobs_by_source": jobs_by_source,
            "jobs_by_city": jobs_by_city,
            "avg_salary_min": round(avg_salary[0], 2) if avg_salary[0] else None,
            "avg_salary_max": round(avg_salary[1], 2) if avg_salary[1] else None,
            "remote_jobs": remote_jobs or 0,
            "last_updated": last_job.created_at if last_job else None
        }
    
    @staticmethod
    def get_unique_cities(db: Session, normalized: bool = True) -> List[str]:
        """
        获取数据库中所有城市列表
        
        Args:
            db: 数据库会话
            normalized: 是否返回归一化后的城市名（默认True）
        
        Returns:
            城市列表，按职位数量排序
        """
        # city 是 JSON 数组，需要展开后统计
        jobs = db.query(Job.city).filter(
            Job.is_active == True,
            Job.city.isnot(None),
            complete_job_filter()
        ).all()
        
        city_counts = {}
        for (city_value,) in jobs:
            for city in flatten_city_values(city_value):
                city_key = normalize_city_option(city) if normalized else city
                if city_key:
                    city_counts[city_key] = city_counts.get(city_key, 0) + 1
        
        # 按职位数量排序
        sorted_cities = sorted(city_counts.keys(), key=lambda x: city_counts[x], reverse=True)
        return sorted_cities
    
    @staticmethod
    def get_city_job_count(db: Session, city: str, days: int = 30) -> int:
        """
        获取指定城市的职位数量
        
        支持模糊匹配："上海" 可以匹配 "上海-静安区"
        """
        from sqlalchemy import cast, String
        from datetime import timedelta
        
        cutoff_date = datetime.utcnow() - timedelta(days=days)
        
        # 获取城市的所有变体
        variants = get_city_variants(city)
        
        # 构建查询条件
        city_conditions = []
        for variant in variants:
            city_conditions.append(cast(Job.city, String).ilike(f'%"{variant}%'))
            # 同时匹配 "上海-xxx" 格式
            city_conditions.append(cast(Job.city, String).ilike(f'%"{variant}-%'))
        
        count = db.query(func.count(Job.id)).filter(
            Job.is_active == True,
            complete_job_filter(),
            or_(*city_conditions),
            or_(
                Job.pub_date >= cutoff_date,
                and_(Job.pub_date.is_(None), Job.created_at >= cutoff_date)
            )
        ).scalar()
        
        return count or 0

    @staticmethod
    def _sort_filter_options(options: Dict[str, int], kind: str) -> List[Dict[str, Any]]:
        if kind == "education":
            order = ["学历不限", "高中/中专", "大专", "本科", "硕士", "博士", "初中"]
        elif kind == "experience":
            order = ["经验不限", "应届生", "实习", "0-1年", "1-3年", "3-5年", "5-10年", "10年以上"]
        else:
            order = []

        order_map = {label: index for index, label in enumerate(order)}
        return [
            {"label": label, "value": label, "count": count}
            for label, count in sorted(
                options.items(),
                key=lambda item: (order_map.get(item[0], 999), -item[1], item[0])
            )
        ]

    @staticmethod
    def get_filter_options(db: Session, days: int = 90, company_limit: int = 80) -> Dict[str, Any]:
        """Return merged filter options for education, experience, and company."""
        query = db.query(
            Job.education_required,
            Job.experience_required,
            Job.company,
        ).filter(Job.is_active == True)
        query = query.filter(complete_job_filter())

        if days:
            cutoff_date = datetime.utcnow() - timedelta(days=days)
            query = query.filter(
                or_(
                    Job.pub_date >= cutoff_date,
                    and_(Job.pub_date.is_(None), Job.created_at >= cutoff_date)
                )
            )

        education_counts: Dict[str, int] = {}
        experience_counts: Dict[str, int] = {}
        company_counts: Dict[str, int] = {}

        for education, experience, company in query.all():
            normalized_education = normalize_education(education)
            if normalized_education:
                education_counts[normalized_education] = education_counts.get(normalized_education, 0) + 1

            normalized_experience = normalize_experience(experience)
            if normalized_experience:
                experience_counts[normalized_experience] = experience_counts.get(normalized_experience, 0) + 1

            normalized_company = normalize_company(company)
            if normalized_company:
                company_counts[normalized_company] = company_counts.get(normalized_company, 0) + 1

        company_options = [
            {"label": label, "value": label, "count": count}
            for label, count in sorted(company_counts.items(), key=lambda item: (-item[1], item[0]))[:company_limit]
        ]

        return {
            "education": [{"label": "学历不限", "value": "", "count": None}] + JobService._sort_filter_options(education_counts, "education"),
            "experience": [{"label": "经验不限", "value": "", "count": None}] + JobService._sort_filter_options(experience_counts, "experience"),
            "company": [{"label": "公司不限", "value": "", "count": None}] + company_options,
        }
    
    @staticmethod
    def suggest_corrections(db: Session, query: Optional[str], limit: int = 3) -> List[str]:
        if not query:
            return []

        normalized_query = JobService.normalize_search_value(query)
        if not normalized_query or len(normalized_query) < 2:
            return []

        candidates = set()
        companies = db.query(Job.company_normalized).filter(
            Job.company_normalized.isnot(None),
            Job.is_active == True,
            complete_job_filter(),
        ).limit(500).all()
        titles = db.query(Job.title_normalized).filter(
            Job.title_normalized.isnot(None),
            Job.is_active == True,
            complete_job_filter(),
        ).limit(500).all()
        for (value,) in companies + titles:
            if value:
                candidates.add(value)
        for city in HOT_CITIES:
            candidates.add(JobService.normalize_search_value(city))

        compact_map = {c.replace(' ', ''): c for c in candidates if c}
        matches = difflib.get_close_matches(normalized_query.replace(' ', ''), list(compact_map.keys()), n=limit, cutoff=0.6)
        return [compact_map[m] for m in matches]

    @staticmethod
    def get_search_suggestions(db: Session, query: Optional[str], limit: int = 8) -> List[Dict[str, Any]]:
        query = (query or '').strip()
        normalized_query = JobService.normalize_search_value(query) or ''
        suggestions: List[Dict[str, Any]] = []
        seen = set()

        def _push(text: Optional[str], kind: str, score: float):
            if not text:
                return
            key = (text.lower(), kind)
            if key in seen:
                return
            seen.add(key)
            suggestions.append({
                'text': text,
                'type': kind,
                'score': score,
            })

        if normalized_query:
            company_rows = db.query(Job.company, func.count(Job.id).label('cnt')).filter(
                Job.is_active == True,
                complete_job_filter(),
                or_(Job.company_normalized.ilike(f'%{normalized_query}%'), Job.company.ilike(f'%{query}%'))
            ).group_by(Job.company).order_by(desc('cnt')).limit(limit).all()
            for company, cnt in company_rows:
                _push(company, 'company', 100 + cnt)

            title_rows = db.query(Job.title, func.count(Job.id).label('cnt')).filter(
                Job.is_active == True,
                complete_job_filter(),
                or_(Job.title_normalized.ilike(f'%{normalized_query}%'), Job.title.ilike(f'%{query}%'))
            ).group_by(Job.title).order_by(desc('cnt')).limit(limit).all()
            for title, cnt in title_rows:
                _push(title, 'title', 90 + cnt)

            skill_rows = db.query(Job.skills).filter(Job.is_active == True, complete_job_filter(), Job.skills.isnot(None)).limit(200).all()
            skill_counter = {}
            for (skills,) in skill_rows:
                if not isinstance(skills, list):
                    continue
                for skill in skills:
                    if skill and normalized_query in JobService.normalize_search_value(skill or ''):
                        skill_counter[skill] = skill_counter.get(skill, 0) + 1
            for skill, cnt in sorted(skill_counter.items(), key=lambda x: x[1], reverse=True)[:limit]:
                _push(skill, 'skill', 80 + cnt)

        for correction in JobService.suggest_corrections(db, query, limit=2):
            _push(correction, 'correction', 120)

        suggestions.sort(key=lambda x: x['score'], reverse=True)
        return suggestions[:limit]

    @staticmethod
    def log_search_query(
        db: Session,
        query: str,
        normalized_query: Optional[str] = None,
        corrected_query: Optional[str] = None,
        query_type: Optional[str] = None,
        city: Optional[str] = None,
        result_count: int = 0,
        suggestion_count: int = 0,
        zero_result: bool = False,
        used_fallback: bool = False,
        latency_ms: Optional[int] = None,
        sort_version: str = 'discover_v2',
    ) -> SearchQueryLog:
        log = SearchQueryLog(
            query=query or '',
            normalized_query=normalized_query,
            corrected_query=corrected_query,
            query_type=query_type,
            city=city,
            result_count=result_count,
            suggestion_count=suggestion_count,
            zero_result=zero_result,
            used_fallback=used_fallback,
            latency_ms=latency_ms,
            sort_version=sort_version,
        )
        db.add(log)
        db.commit()
        db.refresh(log)
        return log

    @staticmethod
    def get_search_logs(db: Session, limit: int = 50) -> List[SearchQueryLog]:
        return db.query(SearchQueryLog).order_by(desc(SearchQueryLog.created_at)).limit(limit).all()

    @staticmethod
    def backfill_search_fields(db: Session, batch_size: int = 200) -> Dict[str, int]:
        stats = {'updated': 0}
        offset = 0
        while True:
            jobs = db.query(Job).order_by(Job.id).offset(offset).limit(batch_size).all()
            if not jobs:
                break
            for job in jobs:
                payload = JobService.enrich_search_fields({
                    'title': job.title,
                    'company': job.company,
                    'city': job.city,
                    'salary_min': job.salary_min,
                    'salary_max': job.salary_max,
                    'salary_raw': job.salary_raw,
                    'description': job.description,
                    'benefits': job.benefits,
                    'company_intro': job.company_intro,
                    'job_requirements': job.job_requirements,
                    'job_responsibilities': job.job_responsibilities,
                    'company_size': job.company_size,
                    'company_industry': job.company_industry,
                    'experience_required': job.experience_required,
                    'education_required': job.education_required,
                    'job_type': job.job_type,
                    'tags': job.tags,
                    'skills': job.skills,
                    'publisher_name': job.publisher_name,
                    'company_address': job.company_address,
                    'application_url': job.application_url,
                    'contact_email': job.contact_email,
                    'contact_wechat': job.contact_wechat,
                })
                job.title_normalized = payload.get('title_normalized')
                job.company_normalized = payload.get('company_normalized')
                job.search_text = payload.get('search_text')
                job.search_quality_score = payload.get('search_quality_score')
                stats['updated'] += 1
            db.commit()
            offset += batch_size
        return stats

    @staticmethod
    def get_unique_sources(db: Session) -> List[str]:
        """Get list of unique sources in the database."""
        sources = db.query(Job.source).filter(Job.is_active == True, complete_job_filter()).distinct().all()
        return [source[0] for source in sources]
    
    @staticmethod
    def get_last_scrape_time(db: Session, source: str) -> Optional[datetime]:
        """
        Get the last scrape time for a specific source.
        
        Returns:
            datetime: Last scrape time, or None if never scraped
        """
        # Get the most recent job's last_scraped_at for this source
        last_job = db.query(Job).filter(
            Job.source == source,
            Job.last_scraped_at.isnot(None)
        ).order_by(desc(Job.last_scraped_at)).first()
        
        if last_job and last_job.last_scraped_at:
            return last_job.last_scraped_at
        
        # Fallback: check scrape logs
        last_log = db.query(JobScrapeLog).filter(
            JobScrapeLog.source == source,
            JobScrapeLog.status == "completed"
        ).order_by(desc(JobScrapeLog.finished_at)).first()
        
        if last_log and last_log.finished_at:
            return last_log.finished_at
        
        return None


class ScrapeLogService:
    """Service for managing scrape logs."""
    
    @staticmethod
    def create_log(
        db: Session, 
        source: str, 
        keyword: Optional[str] = None,
        city: Optional[str] = None
    ) -> JobScrapeLog:
        """Create a new scrape log entry."""
        log = JobScrapeLog(
            source=source,
            keyword=keyword,
            city=city,
            status="running"
        )
        db.add(log)
        db.commit()
        db.refresh(log)
        return log
    
    @staticmethod
    def update_log(
        db: Session,
        log_id: int,
        total_found: int = 0,
        new_added: int = 0,
        updated: int = 0,
        failed: int = 0,
        status: str = "completed",
        error_message: Optional[str] = None
    ) -> Optional[JobScrapeLog]:
        """Update a scrape log with results."""
        log = db.query(JobScrapeLog).filter(JobScrapeLog.id == log_id).first()
        if not log:
            return None
        
        log.total_found = total_found
        log.new_added = new_added
        log.updated = updated
        log.failed = failed
        log.status = status
        log.error_message = error_message
        log.finished_at = datetime.now()  # Use local time to match started_at (server_default=func.now())
        
        if log.started_at:
            duration = (log.finished_at - log.started_at).total_seconds()
            log.duration_seconds = int(duration)
        
        db.commit()
        db.refresh(log)
        return log

    @staticmethod
    def mark_stale_running_logs_failed(
        db: Session,
        stale_after_minutes: int,
        error_message: str = "worker_restarted_after_stale_running_log",
    ) -> int:
        """Mark old running logs as failed so watchdog restarts do not leave fake active runs."""
        cutoff = datetime.now() - timedelta(minutes=max(1, int(stale_after_minutes)))
        logs = db.query(JobScrapeLog).filter(
            JobScrapeLog.status == "running",
            JobScrapeLog.started_at < cutoff,
        ).all()

        for log in logs:
            log.status = "failed"
            log.error_message = error_message
            log.finished_at = datetime.now()
            if log.started_at:
                log.duration_seconds = int((log.finished_at - log.started_at).total_seconds())

        if logs:
            db.commit()
        return len(logs)
    
    @staticmethod
    def get_recent_logs(db: Session, limit: int = 20) -> List[JobScrapeLog]:
        """Get recent scrape logs."""
        return db.query(JobScrapeLog).order_by(
            desc(JobScrapeLog.started_at)
        ).limit(limit).all()
    
    @staticmethod
    def get_logs_by_source(db: Session, source: str, limit: int = 10) -> List[JobScrapeLog]:
        """Get scrape logs for a specific source."""
        return db.query(JobScrapeLog).filter(
            JobScrapeLog.source == source
        ).order_by(desc(JobScrapeLog.started_at)).limit(limit).all()
