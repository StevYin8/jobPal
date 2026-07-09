"""
职位智能排序服务

设计原则：
1. 硬过滤 + 软排序：先确保相关性，再排序
2. 城市优先级：先本城市，再其他城市，不跨国
3. 远程工作等同于所有城市
4. 相关性权重最高，防止跨类目推荐

参考：
- LinkedIn Jobs 排序算法
- Boss直聘 推荐算法
- Google Search 相关性算法

排序公式：
最终得分 = 相关性(45%) + 匹配度(25%) + 新鲜度(15%) + 质量(15%)
          - 城市惩罚分（非目标城市降权）
"""

from datetime import datetime, timedelta
import re
from typing import Optional, List, Dict, Any, Tuple, Set
from sqlalchemy.orm import Session, load_only
from sqlalchemy import func, desc, or_, and_, cast, String
from loguru import logger

from app.models.job import Job
from app.models.saved_job import SavedJob
from app.services.job_categories import (
    category_matcher, 
    city_matcher,
    JOB_CATEGORY_TREE,
    ALL_CHINA_CITIES,
    OVERSEAS_REGIONS,
    REMOTE_KEYWORDS,
    CityMatcher
)
from app.services.job_service import JobService, flatten_city_values, normalize_city, get_city_variants, get_nearby_cities
from app.services.job_filter_normalizer import (
    normalize_company,
    normalize_education,
    normalize_experience,
)
from app.services.job_quality import complete_job_filter


class JobRankingService:
    """职位智能排序服务"""
    
    # ============ 权重配置 ============
    # 调整后：提高新鲜度权重，鼓励新职位曝光
    RELEVANCE_WEIGHT = 0.35      # 相关性权重（最重要）
    MATCH_WEIGHT = 0.22          # 用户画像匹配权重
    FRESHNESS_WEIGHT = 0.18      # 新鲜度权重
    QUALITY_WEIGHT = 0.15        # 职位质量权重
    BEHAVIOR_WEIGHT = 0.10       # 行为分（浏览/收藏/申请）
    
    # ============ 城市优先级配置 ============
    CITY_PRIORITY_EXACT = 0       # 完全匹配目标城市
    CITY_PRIORITY_REMOTE = 1      # 远程工作
    CITY_PRIORITY_NEARBY = 2      # 临近城市（同城市圈）
    CITY_PRIORITY_SAME_PROVINCE = 3  # 同省份其他城市
    CITY_PRIORITY_OTHER = 4       # 其他城市
    CITY_PRIORITY_CROSS_REGION = 99  # 跨国（不推荐）
    
    # 城市惩罚分（动态惩罚，临近城市惩罚更小）
    CITY_PENALTY = {
        0: 0,      # 目标城市不惩罚
        1: 0,      # 远程不惩罚
        2: 5,      # 临近城市轻微惩罚（如北京-天津）
        3: 10,     # 同省份中等惩罚
        4: 20,     # 其他城市较重惩罚
        99: 100,   # 跨国直接过滤
    }
    
    # 城市圈定义（临近城市）
    CITY_CLUSTERS = {
        # 京津冀
        "北京": ["天津", "石家庄", "廊坊", "保定"],
        "天津": ["北京", "廊坊", "石家庄"],
        # 长三角
        "上海": ["苏州", "无锡", "嘉兴", "杭州", "南京", "宁波"],
        "杭州": ["上海", "嘉兴", "宁波", "绍兴", "湖州"],
        "苏州": ["上海", "无锡", "南京", "嘉兴"],
        "南京": ["苏州", "无锡", "常州", "镇江"],
        # 珠三角
        "深圳": ["广州", "东莞", "惠州", "珠海", "中山"],
        "广州": ["深圳", "东莞", "佛山", "中山", "珠海"],
        "东莞": ["深圳", "广州", "惠州"],
        # 其他城市圈
        "成都": ["重庆", "绵阳", "德阳", "乐山"],
        "重庆": ["成都"],
        "武汉": ["长沙", "南昌"],
        "西安": ["咸阳"],
        "长沙": ["武汉", "南昌"],
    }
    
    # 省份归属
    PROVINCE_CITIES = {
        "广东": ["广州", "深圳", "东莞", "佛山", "珠海", "中山", "惠州", "汕头", "湛江"],
        "江苏": ["南京", "苏州", "无锡", "常州", "镇江", "南通", "扬州", "徐州"],
        "浙江": ["杭州", "宁波", "温州", "绍兴", "嘉兴", "湖州", "台州", "金华"],
        "山东": ["济南", "青岛", "烟台", "威海", "潍坊", "淄博"],
        "四川": ["成都", "绵阳", "德阳", "乐山", "宜宾"],
        "湖北": ["武汉", "宜昌", "襄阳"],
        "陕西": ["西安", "咸阳", "宝鸡"],
        "湖南": ["长沙", "株洲", "湘潭"],
        "河北": ["石家庄", "保定", "廊坊", "唐山", "邯郸"],
        "河南": ["郑州", "洛阳", "开封"],
        "福建": ["福州", "厦门", "泉州", "漳州"],
        "辽宁": ["沈阳", "大连"],
        "吉林": ["长春"],
        "黑龙江": ["哈尔滨"],
        "安徽": ["合肥", "芜湖"],
        "江西": ["南昌", "九江"],
    }
    
    # ============ 关键词同义词扩展 ============
    KEYWORD_SYNONYMS = {
        # 后端开发
        "java": ["java", "spring", "springboot", "jvm", "mybatis", "后端"],
        "python": ["python", "django", "flask", "fastapi", "后端"],
        "go": ["go", "golang", "gin", "beego"],
        "php": ["php", "laravel", "thinkphp"],
        "node": ["node", "nodejs", "express", "koa"],
        
        # 前端开发  
        "前端": ["前端", "frontend", "vue", "react", "javascript", "typescript", "web"],
        "vue": ["vue", "vuejs", "vue.js", "element", "前端"],
        "react": ["react", "reactjs", "antd", "redux", "前端"],
        
        # 移动开发
        "ios": ["ios", "swift", "objective-c", "苹果", "移动端"],
        "android": ["android", "安卓", "kotlin", "移动端"],
        "flutter": ["flutter", "dart", "跨平台"],
        
        # 算法
        "算法": ["算法", "机器学习", "深度学习", "ai", "人工智能"],
        "nlp": ["nlp", "自然语言", "大模型", "llm", "gpt"],
        "cv": ["cv", "计算机视觉", "图像", "视觉"],
        
        # 数据
        "数据分析": ["数据分析", "bi", "数据运营", "sql"],
        "大数据": ["大数据", "spark", "flink", "hadoop", "数据仓库"],
        
        # 产品
        "产品": ["产品", "产品经理", "pm", "需求"],
        "产品经理": ["产品经理", "pm", "产品"],
        
        # 设计
        "设计": ["设计", "ui", "ux", "视觉", "交互"],
        "ui": ["ui", "ux", "设计", "界面", "视觉"],
        
        # 运营
        "运营": ["运营", "用户运营", "内容运营", "活动运营"],
        
        # 测试
        "测试": ["测试", "qa", "自动化测试", "测试开发"],
    }

    # ============ 公司别名 / 岗位词典 ============
    COMPANY_ALIASES = {
        "字节跳动": ["字节", "字节跳动", "抖音", "bytedance"],
        "小红书": ["小红书", "red", "rednote", "小红薯"],
        "腾讯": ["腾讯", "tencent", "腾讯科技"],
        "阿里云": ["阿里云", "阿里", "aliyun", "阿里巴巴云"],
        "阿里巴巴": ["阿里巴巴", "阿里", "淘宝", "天猫", "alibaba"],
        "DJI": ["dji", "大疆", "大疆创新"],
        "滴滴": ["滴滴", "滴滴出行", "didi"],
        "华为": ["华为", "huawei"],
        "百度": ["百度", "baidu"],
        "快手": ["快手", "kuaishou", "可灵"],
        "哔哩哔哩": ["哔哩哔哩", "bilibili", "b站"],
        "网易": ["网易", "netease"],
        "旷视科技": ["旷视", "megvii", "旷视科技"],
        "寒武纪": ["寒武纪", "cambricon"],
        "叠纸游戏": ["叠纸", "papergames", "叠纸游戏"],
        "鹰角网络": ["鹰角", "hypergryph", "鹰角网络"],
        "巨人网络": ["巨人", "giant", "巨人网络"],
    }

    ROLE_ALIASES = {
        "产品经理": ["产品经理", "pm", "product manager", "产品"],
        "后端工程师": ["后端", "后端开发", "后端工程师", "backend", "服务端", "服务端开发"],
        "前端工程师": ["前端", "前端开发", "前端工程师", "frontend", "web前端"],
        "算法工程师": ["算法", "算法工程师", "ai", "机器学习", "深度学习"],
        "数据分析师": ["数据分析", "数据分析师", "bi", "商分"],
        "运营": ["运营", "用户运营", "内容运营", "增长运营"],
        "设计师": ["设计", "ui", "ux", "视觉", "交互"],
        "测试工程师": ["测试", "qa", "测试开发", "自动化测试"],
        "golang": ["golang", "go"],
        "java": ["java"],
        "python": ["python"],
        "c++": ["c++", "cpp"],
    }
    
    def __init__(self):
        self.category_matcher = category_matcher
        self.city_matcher = city_matcher
        self.company_alias_to_canonical = self._build_company_alias_map()
        self.role_alias_to_canonical = self._build_role_alias_map()

    def _build_company_alias_map(self) -> Dict[str, str]:
        alias_map: Dict[str, str] = {}
        for canonical, aliases in self.COMPANY_ALIASES.items():
            alias_map[canonical.lower()] = canonical
            for alias in aliases:
                alias_map[alias.lower()] = canonical
        return alias_map

    def _build_role_alias_map(self) -> Dict[str, str]:
        alias_map: Dict[str, str] = {}
        for canonical, aliases in self.ROLE_ALIASES.items():
            alias_map[canonical.lower()] = canonical
            for alias in aliases:
                alias_map[alias.lower()] = canonical
        return alias_map

    def _normalize_query(self, query: str) -> str:
        if not query:
            return ""
        normalized = query.strip().lower()
        normalized = normalized.replace("/", " ").replace("，", " ").replace(",", " ")
        normalized = normalized.replace("（", " ").replace("）", " ").replace("(", " ").replace(")", " ")
        normalized = re.sub(r'([a-zA-Z]+)([一-龥])', r'\1 \2', normalized)
        normalized = re.sub(r'([一-龥])([a-zA-Z]+)', r'\1 \2', normalized)
        normalized = re.sub(r'\s+', ' ', normalized)
        return normalized.strip()

    def _tokenize_query(self, query: str) -> List[str]:
        normalized = self._normalize_query(query)
        if not normalized:
            return []
        tokens = [t for t in normalized.split(' ') if t]
        # 追加中文连写片段，方便处理“小红书产品经理”这类无空格输入
        compact = normalized.replace(' ', '')
        if compact and compact not in tokens:
            tokens.append(compact)
        return tokens

    def _analyze_query(self, query: str) -> Dict[str, Any]:
        normalized = self._normalize_query(query)
        tokens = self._tokenize_query(query)
        company_terms: List[str] = []
        role_terms: List[str] = []
        skill_terms: List[str] = []
        city_terms: List[str] = []
        company_canonicals: Set[str] = set()
        role_canonicals: Set[str] = set()

        for alias, canonical in self.company_alias_to_canonical.items():
            if alias and (alias in normalized or alias in ''.join(tokens)):
                company_terms.append(alias)
                company_canonicals.add(canonical)

        for alias, canonical in self.role_alias_to_canonical.items():
            if alias and (alias in normalized or alias in ''.join(tokens)):
                role_terms.append(alias)
                role_canonicals.add(canonical)

        for key, synonyms in self.KEYWORD_SYNONYMS.items():
            syns = [key.lower(), *[s.lower() for s in synonyms]]
            if any(s in normalized for s in syns):
                skill_terms.extend(syns)

        compact_query = normalized.replace(' ', '')
        for city in ALL_CHINA_CITIES:
            normalized_city = normalize_city(city).lower()
            if normalized_city in normalized or normalized_city in compact_query:
                city_terms.append(normalize_city(city))

        company_terms = sorted(set(company_terms))
        role_terms = sorted(set(role_terms))
        skill_terms = sorted(set(skill_terms))
        city_terms = sorted(set(city_terms))

        has_company = bool(company_terms or company_canonicals)
        has_role = bool(role_terms or role_canonicals)
        has_skill = bool(skill_terms)
        has_city = bool(city_terms)

        if has_company and (has_role or has_skill or has_city):
            query_type = 'mixed_query'
        elif has_role:
            query_type = 'role_query'
        elif has_skill and has_city:
            query_type = 'mixed_query'
        elif has_skill:
            query_type = 'skill_query'
        elif has_company:
            query_type = 'company_query'
        elif has_city:
            query_type = 'city_query'
        else:
            query_type = 'unknown_query'

        free_terms = [t for t in tokens if t not in company_terms and t not in role_terms and t not in skill_terms and t not in [c.lower() for c in city_terms]]

        return {
            'raw_query': query,
            'normalized_query': normalized,
            'tokens': tokens,
            'company_terms': company_terms,
            'company_canonicals': sorted(company_canonicals),
            'role_terms': role_terms,
            'role_canonicals': sorted(role_canonicals),
            'skill_terms': skill_terms,
            'city_terms': city_terms,
            'free_terms': free_terms,
            'query_type': query_type,
        }

    def _match_company(self, job: Job, query_info: Dict[str, Any]) -> str:
        company_lower = (job.company or '').lower()
        normalized_query = query_info.get('normalized_query', '')
        canonicals = [c.lower() for c in query_info.get('company_canonicals', [])]
        aliases = [a.lower() for a in query_info.get('company_terms', [])]

        if not company_lower or not (canonicals or aliases):
            return 'none'

        if any(c == company_lower for c in canonicals):
            return 'exact'
        if any(c in company_lower or company_lower in c for c in canonicals):
            return 'canonical'

        for canonical in query_info.get('company_canonicals', []):
            for alias in self.COMPANY_ALIASES.get(canonical, []):
                alias_lower = alias.lower()
                if alias_lower == company_lower:
                    return 'exact'
                if alias_lower in company_lower:
                    return 'alias'

        if any(a == company_lower for a in aliases):
            return 'exact'
        if any(a in company_lower for a in aliases):
            return 'alias'
        if normalized_query and normalized_query in company_lower:
            return 'phrase'
        return 'none'

    def _match_role(self, job: Job, query_info: Dict[str, Any]) -> str:
        title_lower = (job.title or '').lower()
        description_lower = (job.description or '').lower()
        normalized_query = query_info.get('normalized_query', '')
        role_terms = query_info.get('role_terms', []) + query_info.get('skill_terms', []) + query_info.get('free_terms', [])
        title_compact = title_lower.replace(' ', '')
        query_compact = normalized_query.replace(' ', '')

        if not title_lower or not (normalized_query or role_terms):
            return 'none'

        if normalized_query and (normalized_query == title_lower or query_compact == title_compact):
            return 'exact'
        if normalized_query and (normalized_query in title_lower or query_compact in title_compact):
            return 'phrase'
        if any(term and (term in title_lower or term in title_compact) for term in role_terms):
            return 'title'

        tags = [*(job.skills or []), *(job.tags or [])]
        tags_lower = ' '.join(str(t).lower() for t in tags)
        if any(term and term in tags_lower for term in role_terms):
            return 'tags'
        if any(term and term in description_lower for term in role_terms):
            return 'description'
        return 'none'

    def _build_text_conditions(self, field, terms: List[str]):
        return [field.ilike(f'%{term}%') for term in sorted({t for t in terms if t})]

    def _build_behavior_map(self, db: Session, jobs: List[Job]) -> Dict[int, int]:
        job_ids = [job.id for job in jobs if job and job.id]
        if not job_ids:
            return {}
        rows = db.query(SavedJob.job_id, func.count(SavedJob.id)).filter(
            SavedJob.job_id.in_(job_ids)
        ).group_by(SavedJob.job_id).all()
        return {job_id: count for job_id, count in rows}

    def _calculate_behavior_score(self, job: Job, favorite_count: int = 0) -> float:
        score = 0.0
        views = max(job.view_count or 0, 0)
        applies = max(job.apply_count or 0, 0)
        favorites = max(favorite_count or 0, 0)

        score += min(35, views * 1.2)
        score += min(35, applies * 8.0)
        score += min(20, favorites * 5.0)

        ctr = 0.0
        if views > 0:
            ctr = min(1.0, applies / views)
        score += ctr * 10
        return min(100, score)

    def _get_zero_result_fallback_jobs(
        self,
        db: Session,
        target_cities: List[str],
        source: Optional[str],
        days: int,
        limit: int = 80,
    ) -> List[Job]:
        query = db.query(Job).filter(Job.is_active == True, complete_job_filter())
        cutoff = datetime.utcnow() - timedelta(days=days)
        query = query.filter(or_(Job.pub_date >= cutoff, and_(Job.pub_date.is_(None), Job.created_at >= cutoff)))
        if source:
            query = query.filter(Job.source == source)
        if target_cities:
            city_conditions = []
            for city in target_cities:
                for variant in get_city_variants(city):
                    city_conditions.append(cast(Job.city, String).ilike(f'%"{variant}%'))
            if city_conditions:
                query = query.filter(or_(*city_conditions, Job.is_remote == True))
        return query.order_by(desc(Job.search_quality_score), desc(Job.apply_count), desc(Job.pub_date), desc(Job.created_at)).limit(limit).all()

    def _should_use_recent_feed(
        self,
        search_term: str,
        user_intention: Dict,
        target_cities: List[str],
        source: Optional[str],
        salary_min: Optional[int],
        salary_max: Optional[int],
        is_remote: Optional[bool],
        education: Optional[str],
        experience: Optional[str],
        company: Optional[str],
        exclude_ids: Optional[List[int]],
    ) -> bool:
        """Default empty search should be a lightweight feed, not full smart ranking."""
        return (
            not search_term
            and not user_intention
            and not target_cities
            and not source
            and salary_min is None
            and salary_max is None
            and is_remote is None
            and not normalize_education(education)
            and not normalize_experience(experience)
            and not normalize_company(company)
            and not exclude_ids
        )

    def _recent_feed_item_to_dict(self, job: Job) -> Dict[str, Any]:
        return {
            "id": job.id,
            "title": job.title,
            "company": job.company,
            "city": flatten_city_values(job.city),
            "salary_min": job.salary_min,
            "salary_max": job.salary_max,
            "salary_raw": job.salary_raw,
            "company_size": job.company_size,
            "experience_required": normalize_experience(job.experience_required) or job.experience_required,
            "education_required": normalize_education(job.education_required) or job.education_required,
            "job_type": job.job_type,
            "is_remote": job.is_remote,
            "tags": job.tags,
            "skills": job.skills,
            "source": job.source,
            "url": job.url,
            "publisher_name": job.publisher_name,
            "pub_date": job.pub_date.isoformat() if job.pub_date else None,
            "created_at": job.created_at.isoformat() if job.created_at else None,
            "search_quality_score": job.search_quality_score,
        }

    def _recent_jobs_feed(
        self,
        db: Session,
        days: int,
        page: int,
        page_size: int,
        query_info: Dict[str, Any],
        include_total: bool = True,
    ) -> Dict[str, Any]:
        query = db.query(Job).options(
            load_only(
                Job.id,
                Job.title,
                Job.company,
                Job.city,
                Job.salary_min,
                Job.salary_max,
                Job.salary_raw,
                Job.company_size,
                Job.experience_required,
                Job.education_required,
                Job.job_type,
                Job.is_remote,
                Job.tags,
                Job.skills,
                Job.source,
                Job.url,
                Job.publisher_name,
                Job.pub_date,
                Job.created_at,
                Job.search_quality_score,
            )
        ).filter(Job.is_active == True, complete_job_filter())

        if days:
            cutoff_date = datetime.utcnow() - timedelta(days=days)
            query = query.filter(
                or_(
                    Job.pub_date >= cutoff_date,
                    and_(Job.pub_date.is_(None), Job.created_at >= cutoff_date)
                )
            )

        offset = (page - 1) * page_size
        jobs = (
            query.order_by(
                desc(Job.search_quality_score),
                desc(Job.apply_count),
                desc(Job.pub_date),
                desc(Job.created_at),
            )
            .offset(offset)
            .limit(page_size if include_total else page_size + 1)
            .all()
        )
        has_more = False
        if include_total:
            total = query.count()
        else:
            has_more = len(jobs) > page_size
            jobs = jobs[:page_size]
            total = offset + len(jobs) + (1 if has_more else 0)

        return {
            "total": total or 0,
            "page": page,
            "page_size": page_size,
            "items": [self._recent_feed_item_to_dict(job) for job in jobs],
            "has_more_in_city": False,
            "other_city_count": 0,
            "suggestions": [],
            "corrected_query": None,
            "fallback_reason": None,
            "query_info": query_info,
        }

    
    def search_and_rank(
        self,
        db: Session,
        keyword: Optional[str] = None,
        user_intention: Optional[Dict] = None,
        city: Optional[str] = None,
        source: Optional[str] = None,
        salary_min: Optional[int] = None,
        salary_max: Optional[int] = None,
        is_remote: Optional[bool] = None,
        education: Optional[str] = None,
        experience: Optional[str] = None,
        company: Optional[str] = None,
        days: int = 30,
        page: int = 1,
        page_size: int = 20,
        exclude_ids: Optional[List[int]] = None,
        include_total: bool = True,
    ) -> Dict[str, Any]:
        """
        智能搜索并排序职位
        
        核心流程：
        1. 召回阶段：硬过滤不相关职位
        2. 计算阶段：计算综合得分
        3. 排序阶段：城市分层 + 分数排序
        4. 分页阶段：返回指定页
        
        Args:
            keyword: 搜索关键词
            user_intention: 用户求职意向 {
                "position": "Java工程师",
                "work_cities": ["北京", "上海"],
                "salary_min": 15000,
                "salary_max": 30000,
                "experience": "3-5年",
                "job_type": "full_time"
            }
            city: 筛选城市（优先级高于 user_intention）
            其他参数同原有 search_jobs
        
        Returns:
            {
                "total": 总数,
                "page": 当前页,
                "page_size": 每页数量,
                "items": [职位列表，带匹配分数],
                "has_more_in_city": 本城市是否还有更多,
                "other_city_count": 其他城市职位数
            }
        """
        user_intention = user_intention or {}
        
        # 合并城市条件（筛选器优先）
        target_cities = []
        if city:
            target_cities = [city]
        elif user_intention.get("work_cities"):
            target_cities = user_intention["work_cities"]
        
        # 确定搜索关键词。公司筛选也必须进入召回，否则 company-only 查询
        # 会先取近期 500 条再过滤，容易把真实存在的公司职位过滤成 0。
        base_search_term = keyword or user_intention.get("position", "")
        company_search_term = normalize_company(company) if company else None
        if company_search_term and company_search_term not in base_search_term:
            search_term = f"{company_search_term} {base_search_term}".strip()
        else:
            search_term = base_search_term
        query_info = self._analyze_query(search_term)
        if not target_cities and query_info.get('city_terms'):
            target_cities = query_info['city_terms']
        
        logger.info(f"[JobRanking] 开始搜索: keyword={search_term}, query_type={query_info.get('query_type')}, cities={target_cities}")

        if self._should_use_recent_feed(
            search_term=search_term,
            user_intention=user_intention,
            target_cities=target_cities,
            source=source,
            salary_min=salary_min,
            salary_max=salary_max,
            is_remote=is_remote,
            education=education,
            experience=experience,
            company=company,
            exclude_ids=exclude_ids,
        ):
            result = self._recent_jobs_feed(
                db=db,
                days=days,
                page=page,
                page_size=page_size,
                query_info=query_info,
                include_total=include_total,
            )
            logger.info(f"[JobRanking] recent feed 返回数量: {len(result['items'])}, 总数: {result['total']}")
            return result

        suggestions = [item['text'] for item in JobService.get_search_suggestions(db, search_term, limit=6)] if search_term else []
        corrected_query = None
        fallback_reason = None

        # ===== 阶段1：召回（硬过滤） =====
        recalled_jobs = self._recall_jobs(
            db=db,
            search_term=search_term,
            query_info=query_info,
            target_cities=target_cities,
            source=source,
            salary_min=salary_min,
            salary_max=salary_max,
            is_remote=is_remote,
            days=days,
            exclude_ids=exclude_ids,
        )
        recalled_jobs = self._filter_by_normalized_options(
            recalled_jobs,
            education=education,
            experience=experience,
            company=company,
        )

        if not recalled_jobs and search_term:
            corrections = JobService.suggest_corrections(db, search_term, limit=1)
            if corrections:
                corrected_query = corrections[0]
                corrected_info = self._analyze_query(corrected_query)
                recalled_jobs = self._recall_jobs(
                    db=db,
                    search_term=corrected_query,
                    query_info=corrected_info,
                    target_cities=target_cities or corrected_info.get('city_terms', []),
                    source=source,
                    salary_min=salary_min,
                    salary_max=salary_max,
                    is_remote=is_remote,
                    days=days,
                    exclude_ids=exclude_ids,
                )
                if recalled_jobs:
                    query_info = corrected_info
                recalled_jobs = self._filter_by_normalized_options(
                    recalled_jobs,
                    education=education,
                    experience=experience,
                    company=company,
                )

        logger.info(f"[JobRanking] 召回数量: {len(recalled_jobs)}")

        if not recalled_jobs:
            recalled_jobs = self._get_zero_result_fallback_jobs(db, target_cities, source, days, limit=max(page_size * 4, 40))
            recalled_jobs = self._filter_by_normalized_options(
                recalled_jobs,
                education=education,
                experience=experience,
                company=company,
            )
            if recalled_jobs:
                fallback_reason = '未命中精确搜索结果，已返回近期高质量职位供兜底浏览'

        if not recalled_jobs:
            return {
                "total": 0,
                "page": page,
                "page_size": page_size,
                "items": [],
                "has_more_in_city": False,
                "other_city_count": 0,
                "suggestions": suggestions,
                "corrected_query": corrected_query,
                "fallback_reason": fallback_reason,
                "query_info": query_info,
            }
        
        # ===== 阶段2：计算得分 =====
        behavior_map = self._build_behavior_map(db, recalled_jobs)
        scored_jobs = []
        for job in recalled_jobs:
            score, score_details, city_priority, match_reasons = self._calculate_job_score(
                job=job,
                search_term=corrected_query or search_term,
                query_info=query_info,
                user_intention=user_intention,
                target_cities=target_cities,
                favorite_count=behavior_map.get(job.id, 0),
            )
            scored_jobs.append({
                "job": job,
                "score": score,
                "score_details": score_details,
                "city_priority": city_priority,
                "match_reasons": match_reasons,
            })
        
        # ===== 阶段3：城市分层排序 =====
        # 先按城市优先级分组，再按分数排序
        scored_jobs.sort(key=lambda x: (x["city_priority"], -x["score"]))
        
        # 统计城市分布
        target_city_jobs = [j for j in scored_jobs if j["city_priority"] <= self.CITY_PRIORITY_REMOTE]
        other_city_jobs = [j for j in scored_jobs if j["city_priority"] >= self.CITY_PRIORITY_NEARBY]
        
        # ===== 阶段4：多样性分页 =====
        # 确保每页职位的多样性，避免连续出现同一公司/来源
        scored_jobs = self._apply_diversity(scored_jobs)
        
        total = len(scored_jobs)
        start = (page - 1) * page_size
        end = start + page_size
        page_jobs = scored_jobs[start:end]
        
        # 判断本城市是否还有更多
        has_more_in_city = len(target_city_jobs) > end
        
        # 构建返回结果
        items = []
        for item in page_jobs:
            job = item["job"]
            job_dict = self._job_to_dict(job)
            job_dict["match_score"] = round(item["score"], 1)
            job_dict["score_details"] = item["score_details"]
            job_dict["city_priority"] = item["city_priority"]
            job_dict["match_reasons"] = item["match_reasons"]
            items.append(job_dict)
        
        logger.info(f"[JobRanking] 返回数量: {len(items)}, 总数: {total}")
        
        return {
            "total": total,
            "page": page,
            "page_size": page_size,
            "items": items,
            "has_more_in_city": has_more_in_city,
            "other_city_count": len(other_city_jobs),
            "suggestions": suggestions,
            "corrected_query": corrected_query,
            "fallback_reason": fallback_reason,
            "query_info": query_info,
        }

    def _filter_by_normalized_options(
        self,
        jobs: List[Job],
        education: Optional[str] = None,
        experience: Optional[str] = None,
        company: Optional[str] = None,
    ) -> List[Job]:
        target_education = normalize_education(education)
        target_experience = normalize_experience(experience)
        target_company = normalize_company(company)

        if not target_education and not target_experience and not target_company:
            return jobs

        filtered: List[Job] = []
        for job in jobs:
            if target_education and normalize_education(job.education_required) != target_education:
                continue
            if target_experience and normalize_experience(job.experience_required) != target_experience:
                continue
            if target_company and normalize_company(job.company) != target_company:
                continue
            filtered.append(job)
        return filtered
    
    def _recall_jobs(
        self,
        db: Session,
        search_term: str,
        query_info: Dict[str, Any],
        target_cities: List[str],
        source: Optional[str],
        salary_min: Optional[int],
        salary_max: Optional[int],
        is_remote: Optional[bool],
        days: int,
        exclude_ids: Optional[List[int]],
    ) -> List[Job]:
        """
        召回阶段：基于查询意图做多路召回。
        
        P0 重点：
        1. 公司词要命中公司字段
        2. 岗位词优先命中标题
        3. 组合搜索优先走交集召回
        """
        query = db.query(Job).filter(Job.is_active == True, complete_job_filter())
        
        # 排除指定ID
        if exclude_ids:
            query = query.filter(~Job.id.in_(exclude_ids))
        
        # ===== 查询理解驱动的召回 =====
        if search_term:
            normalized_query = query_info.get('normalized_query', '')
            company_terms = query_info.get('company_terms', []) + [c.lower() for c in query_info.get('company_canonicals', [])]
            role_terms = query_info.get('role_terms', [])
            skill_terms = query_info.get('skill_terms', [])
            free_terms = query_info.get('free_terms', [])
            query_type = query_info.get('query_type')

            company_conditions = self._build_text_conditions(Job.company, company_terms)
            title_conditions = self._build_text_conditions(Job.title, role_terms + skill_terms + free_terms)
            tag_conditions = self._build_text_conditions(cast(Job.tags, String), role_terms + skill_terms)
            skill_conditions = self._build_text_conditions(cast(Job.skills, String), role_terms + skill_terms)
            desc_conditions = self._build_text_conditions(Job.description, free_terms)

            if query_type == 'company_query':
                query = query.filter(or_(*(company_conditions or self._build_text_conditions(Job.company, [normalized_query]))))
            elif query_type in {'role_query', 'skill_query'}:
                role_bucket = title_conditions + tag_conditions + skill_conditions + desc_conditions
                if role_bucket:
                    query = query.filter(or_(*role_bucket))
            elif query_type == 'mixed_query':
                filters = []
                if company_conditions:
                    filters.append(or_(*company_conditions))
                role_bucket = title_conditions + tag_conditions + skill_conditions
                if role_bucket:
                    filters.append(or_(*role_bucket))
                if filters:
                    query = query.filter(and_(*filters))
                else:
                    fallback_bucket = self._build_text_conditions(Job.title, [normalized_query]) + self._build_text_conditions(Job.company, [normalized_query])
                    if fallback_bucket:
                        query = query.filter(or_(*fallback_bucket))
            else:
                broad_bucket = (
                    self._build_text_conditions(Job.title, [normalized_query]) +
                    self._build_text_conditions(Job.company, [normalized_query]) +
                    self._build_text_conditions(cast(Job.tags, String), [normalized_query]) +
                    self._build_text_conditions(cast(Job.skills, String), [normalized_query]) +
                    self._build_text_conditions(Job.description, [normalized_query])
                )
                if broad_bucket:
                    query = query.filter(or_(*broad_bucket))
        
        # ===== 地区过滤（不跨国）=====
        if target_cities:
            # 判断用户是否是中国用户
            user_is_china = any(CityMatcher.is_china_city(c) or c == "远程" for c in target_cities)
            user_is_overseas = any(CityMatcher.is_overseas_city(c) for c in target_cities)
            
            if user_is_china and not user_is_overseas:
                # 中国用户：只看中国城市 + 远程
                # 排除海外城市
                overseas_cities = []
                for region, cities in OVERSEAS_REGIONS.items():
                    overseas_cities.extend(cities)
                
                for overseas_city in overseas_cities:
                    query = query.filter(
                        ~cast(Job.city, String).ilike(f'%"{overseas_city}"%')
                    )
        
        # ===== 其他筛选条件 =====
        
        # 来源
        if source:
            query = query.filter(Job.source == source)
        
        # 薪资
        if salary_min is not None:
            # 职位最高薪资 >= 用户最低期望
            query = query.filter(
                or_(
                    Job.salary_max >= salary_min,
                    Job.salary_max.is_(None)  # 面议的也保留
                )
            )
        if salary_max is not None:
            # 职位最低薪资 <= 用户最高期望
            query = query.filter(
                or_(
                    Job.salary_min <= salary_max,
                    Job.salary_min.is_(None)  # 面议的也保留
                )
            )
        
        # 远程
        if is_remote is not None:
            query = query.filter(Job.is_remote == is_remote)
        
        # 时间
        if days:
            cutoff_date = datetime.utcnow() - timedelta(days=days)
            query = query.filter(
                or_(
                    Job.pub_date >= cutoff_date,
                    and_(Job.pub_date.is_(None), Job.created_at >= cutoff_date)
                )
            )
        
        # 限制召回数量（性能优化）
        # 先按发布时间取最新的，后续再按分数排序
        jobs = query.order_by(desc(Job.pub_date)).limit(500).all()
        
        # ===== 内容去重 =====
        # 同一职位可能因 track_id 等追踪参数不同而重复入库
        # 按 title + company 去重，保留浏览次数最多的那条
        jobs = self._deduplicate_jobs(jobs)
        
        return jobs
    
    def _deduplicate_jobs(self, jobs: List[Job]) -> List[Job]:
        """
        按 title + company 去重，保留浏览次数最多（或最新创建）的那条。
        
        解决同一职位因追踪参数不同重复入库的问题。
        """
        seen: Dict[str, Job] = {}  # key: "title|company" -> best job
        
        for job in jobs:
            key = f"{(job.title or '').strip()}|{(job.company or '').strip()}"
            if key in seen:
                existing = seen[key]
                # 保留浏览次数更多的；若相同则保留更新创建的
                if (job.view_count or 0) > (existing.view_count or 0):
                    seen[key] = job
                elif (job.view_count or 0) == (existing.view_count or 0):
                    if (job.created_at or datetime.min) > (existing.created_at or datetime.min):
                        seen[key] = job
            else:
                seen[key] = job
        
        deduped = list(seen.values())
        removed = len(jobs) - len(deduped)
        if removed > 0:
            logger.info(f"[JobRanking] 去重移除 {removed} 条重复职位")
        
        return deduped
    
    def _calculate_job_score(
        self,
        job: Job,
        search_term: str,
        query_info: Dict[str, Any],
        user_intention: Dict,
        target_cities: List[str],
        favorite_count: int = 0,
    ) -> Tuple[float, Dict, int, List[str]]:
        """
        计算职位综合得分
        
        Returns:
            (最终得分, 得分详情, 城市优先级, 匹配原因列表)
        """
        match_reasons = []  # 匹配原因列表
        
        # 1. 相关性得分
        relevance_score = self._calculate_relevance(job, search_term, query_info)
        hard_bonus, hard_reasons = self._calculate_hard_match_bonus(job, query_info)
        match_reasons.extend(hard_reasons)
        
        # 2. 匹配度得分（同时收集匹配原因）
        match_score, match_reason_details = self._calculate_match_with_reasons(job, user_intention, target_cities)
        match_reasons.extend(match_reason_details)
        
        # 3. 新鲜度得分
        freshness_score = self._calculate_freshness(job)
        if freshness_score >= 85:
            match_reasons.append("最近发布")
        
        # 4. 质量得分
        quality_score = self._calculate_quality(job)
        
        # 5. 行为分
        behavior_score = self._calculate_behavior_score(job, favorite_count)
        if favorite_count > 0 or (job.apply_count or 0) > 0:
            match_reasons.append("行为热度较高")

        # 6. 城市优先级
        city_priority = self._calculate_city_priority(job, target_cities)

        # 加权求和
        base_score = (
            relevance_score * self.RELEVANCE_WEIGHT +
            match_score * self.MATCH_WEIGHT +
            freshness_score * self.FRESHNESS_WEIGHT +
            quality_score * self.QUALITY_WEIGHT +
            behavior_score * self.BEHAVIOR_WEIGHT
        )
        
        # 应用城市惩罚
        city_penalty = self.CITY_PENALTY.get(city_priority, 0)
        final_score = max(0, base_score - city_penalty + hard_bonus)
        
        score_details = {
            "relevance": round(relevance_score, 1),
            "match": round(match_score, 1),
            "freshness": round(freshness_score, 1),
            "quality": round(quality_score, 1),
            "behavior": round(behavior_score, 1),
            "hard_bonus": hard_bonus,
            "city_penalty": city_penalty,
        }
        
        # 限制匹配原因数量（最多3个）
        match_reasons = match_reasons[:3]
        
        return final_score, score_details, city_priority, match_reasons
    
    def _calculate_match_with_reasons(
        self, 
        job: Job, 
        user_intention: Dict,
        target_cities: List[str]
    ) -> Tuple[float, List[str]]:
        """
        计算与用户画像的匹配度，并返回匹配原因
        
        Returns:
            (匹配分数, 匹配原因列表)
        """
        if not user_intention:
            return 50, []
        
        score = 0
        max_score = 0
        reasons = []
        
        # === 薪资匹配（35分）===
        max_score += 35
        user_salary_min = user_intention.get("salary_min", 0)
        user_salary_max = user_intention.get("salary_max", 0)
        
        if user_salary_min == 0 and user_salary_max == 0:
            score += 35  # 用户无期望，满分
        elif job.salary_min and job.salary_max:
            overlap_min = max(user_salary_min, job.salary_min)
            overlap_max = min(user_salary_max, job.salary_max)
            
            if overlap_min <= overlap_max:
                # 有重叠
                overlap_ratio = (overlap_max - overlap_min) / max(1, user_salary_max - user_salary_min)
                score += 25 + overlap_ratio * 10
                if overlap_ratio >= 0.5:
                    reasons.append("薪资匹配")
            elif job.salary_min > user_salary_max:
                # 职位薪资更高（惊喜）
                score += 30
                reasons.append("薪资超预期")
            else:
                # 职位薪资更低
                gap_ratio = (user_salary_min - job.salary_max) / max(1, user_salary_min)
                if gap_ratio <= 0.2:
                    score += 20
                elif gap_ratio <= 0.4:
                    score += 10
                else:
                    score += 5
        else:
            score += 20  # 面议
        
        # === 城市匹配 ===
        max_score += 25
        if target_cities:
            job_cities = job.city or []
            # 检查城市匹配
            city_matched = False
            for job_city in job_cities:
                normalized_job_city = normalize_city(job_city)
                for target_city in target_cities:
                    normalized_target = normalize_city(target_city)
                    if normalized_job_city == normalized_target or target_city in job_city or job_city in target_city:
                        city_matched = True
                        break
                if city_matched:
                    break
            
            if city_matched:
                score += 25
                reasons.append("城市匹配")
            elif job.is_remote:
                score += 25
                reasons.append("远程友好")
            else:
                score += 15
        else:
            score += 20
        
        # === 经验匹配（20分）===
        max_score += 20
        user_exp = user_intention.get("experience", "")
        job_exp = job.experience_required or ""
        
        if not user_exp:
            score += 20
        elif not job_exp or "不限" in job_exp:
            score += 18
            reasons.append("经验不限")
        else:
            if user_exp in job_exp or job_exp in user_exp:
                score += 20
                reasons.append("经验匹配")
            else:
                score += 10
        
        # === 工作类型匹配（20分）===
        max_score += 20
        user_job_type = user_intention.get("job_type", "full_time")
        
        if job.is_remote:
            if user_job_type in ["freelance", "part_time", "remote"]:
                score += 20
            else:
                score += 15
        elif job.job_type:
            if user_job_type.lower() in job.job_type.lower():
                score += 20
            else:
                score += 10
        else:
            score += 15
        
        # === 技能匹配（额外检查）===
        user_position = user_intention.get("position", "")
        if user_position:
            job_skills = set(s.lower() for s in (job.skills or [])) | set(t.lower() for t in (job.tags or []))
            position_keywords = self._expand_keywords(user_position)
            matched_skills = sum(1 for kw in position_keywords if any(kw.lower() in skill for skill in job_skills))
            if matched_skills >= 2:
                reasons.append("技能匹配")
        
        return (score / max_score) * 100 if max_score > 0 else 50, reasons
    
    def _calculate_relevance(self, job: Job, search_term: str, query_info: Dict[str, Any]) -> float:
        """
        计算相关性得分（P0 强化版）

        核心原则：
        - 公司词：company 字段优先于 description
        - 岗位词：title 字段优先于 tags/skills，再优先于 description
        - 混合词：公司 + 岗位双命中优先
        """
        if not search_term:
            return 50

        score = 0
        query_type = query_info.get('query_type')
        company_match = self._match_company(job, query_info)
        role_match = self._match_role(job, query_info)

        company_score_map = {
            'exact': 100,
            'canonical': 92,
            'alias': 85,
            'phrase': 75,
            'none': 0,
        }
        role_score_map = {
            'exact': 100,
            'phrase': 92,
            'title': 82,
            'tags': 68,
            'description': 35,
            'none': 0,
        }

        if query_type == 'company_query':
            score += company_score_map.get(company_match, 0) * 0.75
            score += role_score_map.get(role_match, 0) * 0.10
        elif query_type in {'role_query', 'skill_query'}:
            score += role_score_map.get(role_match, 0) * 0.80
            score += company_score_map.get(company_match, 0) * 0.05
            if role_match == 'description':
                score -= 10
        elif query_type == 'mixed_query':
            score += company_score_map.get(company_match, 0) * 0.40
            score += role_score_map.get(role_match, 0) * 0.45
            if company_match != 'none' and role_match in {'exact', 'phrase', 'title', 'tags'}:
                score += 12
            elif company_match != 'none' or role_match != 'none':
                score += 4
        else:
            title_lower = (job.title or '').lower()
            company_lower = (job.company or '').lower()
            normalized_query = query_info.get('normalized_query', '')
            if normalized_query and normalized_query in title_lower:
                score += 55
            if normalized_query and normalized_query in company_lower:
                score += 45
            if normalized_query and job.description and normalized_query in job.description.lower():
                score += 10

        user_category = self.category_matcher.detect_category(search_term)
        job_category = self.category_matcher.detect_category(job.title)
        if user_category and job_category:
            if user_category[1] == job_category[1]:
                score += 5
            elif not self.category_matcher.is_category_related(user_category, job_category):
                score -= 12

        return min(100, max(0, score))

    def _calculate_hard_match_bonus(self, job: Job, query_info: Dict[str, Any]) -> Tuple[float, List[str]]:
        bonus = 0.0
        reasons: List[str] = []
        query_type = query_info.get('query_type')
        company_match = self._match_company(job, query_info)
        role_match = self._match_role(job, query_info)

        if query_type == 'company_query':
            if company_match == 'exact':
                bonus += 18
                reasons.append('公司精确命中')
            elif company_match in {'canonical', 'alias'}:
                bonus += 12
                reasons.append('公司命中')
        elif query_type in {'role_query', 'skill_query'}:
            if role_match == 'exact':
                bonus += 16
                reasons.append('岗位精确命中')
            elif role_match in {'phrase', 'title'}:
                bonus += 10
                reasons.append('岗位标题命中')
        elif query_type == 'mixed_query':
            if company_match != 'none' and role_match in {'exact', 'phrase', 'title'}:
                bonus += 22
                reasons.append('公司岗位双命中')
            elif company_match != 'none':
                bonus += 8
            elif role_match in {'exact', 'phrase', 'title'}:
                bonus += 8

        return bonus, reasons

    def _calculate_match(self, job: Job, user_intention: Dict) -> float:
        """
        计算与用户画像的匹配度
        
        包含：薪资、城市、经验、工作类型
        """
        if not user_intention:
            return 50
        
        score = 0
        max_score = 0
        
        # === 薪资匹配（35分）===
        max_score += 35
        user_salary_min = user_intention.get("salary_min", 0)
        user_salary_max = user_intention.get("salary_max", 0)
        
        if user_salary_min == 0 and user_salary_max == 0:
            score += 35  # 用户无期望，满分
        elif job.salary_min and job.salary_max:
            # 计算重叠
            overlap_min = max(user_salary_min, job.salary_min)
            overlap_max = min(user_salary_max, job.salary_max)
            
            if overlap_min <= overlap_max:
                # 有重叠
                overlap_ratio = (overlap_max - overlap_min) / max(1, user_salary_max - user_salary_min)
                score += 25 + overlap_ratio * 10
            elif job.salary_min > user_salary_max:
                # 职位薪资更高（惊喜）
                score += 30
            else:
                # 职位薪资更低
                gap_ratio = (user_salary_min - job.salary_max) / max(1, user_salary_min)
                if gap_ratio <= 0.2:
                    score += 20  # 略低
                elif gap_ratio <= 0.4:
                    score += 10  # 较低
                else:
                    score += 5   # 明显低
        else:
            score += 20  # 面议
        
        # === 城市匹配（由 city_priority 处理，这里给基础分）===
        max_score += 25
        score += 20  # 基础分，具体惩罚由 city_priority 处理
        
        # === 经验匹配（20分）===
        max_score += 20
        user_exp = user_intention.get("experience", "")
        job_exp = job.experience_required or ""
        
        if not user_exp:
            score += 20  # 用户无要求
        elif not job_exp:
            score += 15  # 职位无要求（可能不限）
        else:
            # 简单字符串匹配
            if user_exp in job_exp or job_exp in user_exp:
                score += 20
            else:
                score += 10  # 部分匹配
        
        # === 工作类型匹配（20分）===
        max_score += 20
        user_job_type = user_intention.get("job_type", "full_time")
        
        if job.is_remote:
            # 远程对兼职/自由职业友好
            if user_job_type in ["freelance", "part_time", "remote"]:
                score += 20
            else:
                score += 15
        elif job.job_type:
            if user_job_type.lower() in job.job_type.lower():
                score += 20
            else:
                score += 10
        else:
            score += 15  # 默认全职
        
        return (score / max_score) * 100 if max_score > 0 else 50
    
    def _calculate_freshness(self, job: Job) -> float:
        """
        计算新鲜度得分（指数衰减版本）
        
        使用指数衰减函数，新职位优先，老职位逐渐降权
        半衰期设为5天，意味着：
        - 今天: 100分
        - 5天前: 50分
        - 10天前: 25分
        - 15天前: 12.5分
        - 30天前: ~1.5分
        """
        import math
        
        pub_date = job.pub_date or job.created_at
        
        if not pub_date:
            return 30  # 无日期信息给较低分
        
        # 处理时区问题
        now = datetime.utcnow()
        if pub_date.tzinfo is not None:
            pub_date = pub_date.replace(tzinfo=None)
        
        days_ago = (now - pub_date).days
        
        if days_ago < 0:
            days_ago = 0  # 未来日期当作今天
        
        # 指数衰减: score = 100 * e^(-days/half_life_days)
        # half_life_days = 5 意味着5天后分数减半
        half_life_days = 5
        decay_rate = math.log(2) / half_life_days  # 约 0.1386
        
        score = 100 * math.exp(-decay_rate * days_ago)
        
        # 设置最低分，避免老职位分数过低
        return max(5, score)
    
    def _calculate_quality(self, job: Job) -> float:
        """
        计算职位质量得分
        
        基于信息完整度
        """
        score = 0
        
        # 描述完整度
        if job.description:
            desc_len = len(job.description)
            if desc_len > 500:
                score += 25
            elif desc_len > 200:
                score += 15
            elif desc_len > 50:
                score += 5
        
        # 薪资信息
        if job.salary_min and job.salary_max:
            score += 20
        elif job.salary_raw:
            score += 10
        
        # 技能/标签
        tag_count = len(job.skills or []) + len(job.tags or [])
        if tag_count > 0:
            score += min(15, tag_count * 3)
        
        # 公司信息
        if job.company:
            score += 10
        if job.company_size:
            score += 5
        if job.company_industry:
            score += 5
        
        # 联系方式
        if job.contact_email or job.contact_wechat or job.application_url:
            score += 15
        
        # 福利信息
        if job.benefits:
            score += 5

        if getattr(job, "search_quality_score", None):
            score = max(score, min(100, float(job.search_quality_score)))

        return min(100, score)
    
    def _calculate_city_priority(self, job: Job, target_cities: List[str]) -> int:
        """
        计算城市优先级（动态版本）
        
        Returns:
            0: 目标城市
            1: 远程工作
            2: 临近城市（同城市圈）
            3: 同省份
            4: 其他城市
            99: 跨国
        """
        if not target_cities:
            return 0  # 用户无城市偏好
        
        # 检查远程
        if job.is_remote:
            return self.CITY_PRIORITY_REMOTE
        
        job_cities = flatten_city_values(job.city)
        if not job_cities:
            return self.CITY_PRIORITY_OTHER  # 无城市信息
        
        # 归一化目标城市
        target_city_values = flatten_city_values(target_cities)
        normalized_targets = [normalize_city(c) for c in target_city_values]
        
        best_priority = 99
        
        for job_city in job_cities:
            # 检查远程关键词
            if CityMatcher.is_remote(job_city):
                best_priority = min(best_priority, self.CITY_PRIORITY_REMOTE)
                continue
            
            normalized_job_city = normalize_city(job_city)
            
            for target_city, normalized_target in zip(target_city_values, normalized_targets):
                # 1. 精确匹配目标城市
                if normalized_job_city == normalized_target:
                    return self.CITY_PRIORITY_EXACT
                if target_city in job_city or job_city in target_city:
                    return self.CITY_PRIORITY_EXACT
                
                # 2. 检查是否临近城市（同城市圈）
                if self._is_nearby_city(normalized_job_city, normalized_target):
                    best_priority = min(best_priority, self.CITY_PRIORITY_NEARBY)
                    continue
                
                # 3. 检查是否同省份
                if self._is_same_province(normalized_job_city, normalized_target):
                    best_priority = min(best_priority, self.CITY_PRIORITY_SAME_PROVINCE)
                    continue
                
                # 4. 检查是否同国家（不跨国）
                if CityMatcher.is_same_region(job_city, target_city):
                    best_priority = min(best_priority, self.CITY_PRIORITY_OTHER)
        
        return best_priority
    
    def _is_nearby_city(self, city1: str, city2: str) -> bool:
        """检查两个城市是否临近（同城市圈）"""
        # 直接查找
        nearby = self.CITY_CLUSTERS.get(city1, [])
        if city2 in nearby:
            return True
        
        nearby = self.CITY_CLUSTERS.get(city2, [])
        if city1 in nearby:
            return True
        
        return False
    
    def _is_same_province(self, city1: str, city2: str) -> bool:
        """检查两个城市是否同省份"""
        for province, cities in self.PROVINCE_CITIES.items():
            if city1 in cities and city2 in cities:
                return True
        return False
    
    def _apply_diversity(self, scored_jobs: List[Dict]) -> List[Dict]:
        """
        应用多样性采样，避免连续出现同一公司的职位
        
        规则：
        1. 同一公司的职位不能连续超过2个
        2. 保持城市优先级分层
        """
        if len(scored_jobs) <= 3:
            return scored_jobs
        
        result = []
        remaining = scored_jobs.copy()
        
        # 按城市优先级分组
        priority_groups = {}
        for job in remaining:
            priority = job["city_priority"]
            if priority not in priority_groups:
                priority_groups[priority] = []
            priority_groups[priority].append(job)
        
        # 按优先级顺序处理每个分组
        for priority in sorted(priority_groups.keys()):
            group = priority_groups[priority]
            result.extend(self._diversify_group(group))
        
        return result
    
    def _diversify_group(self, jobs: List[Dict]) -> List[Dict]:
        """对同一城市优先级组内的职位进行多样性排序，避免同一公司连续出现"""
        if len(jobs) <= 3:
            return jobs
        
        result = []
        remaining = jobs.copy()
        consecutive_company_count = 0
        last_company = None
        
        while remaining:
            best_idx = 0
            best_score = -float('inf')
            
            for i, job in enumerate(remaining):
                company = job["job"].company
                score = job["score"]
                
                # 同一公司连续超过2个后惩罚
                penalty = 0
                if company == last_company and consecutive_company_count >= 2:
                    penalty = 30
                
                adjusted_score = score - penalty
                
                if adjusted_score > best_score:
                    best_score = adjusted_score
                    best_idx = i
            
            selected = remaining.pop(best_idx)
            result.append(selected)
            
            # 更新连续计数
            company = selected["job"].company
            if company == last_company:
                consecutive_company_count += 1
            else:
                consecutive_company_count = 1
                last_company = company
        
        return result
    
    def _expand_keywords(self, keyword: str) -> List[str]:
        """扩展关键词（同义词）"""
        if not keyword:
            return []
        
        keyword_lower = keyword.lower()
        result = {keyword_lower}
        
        # 从同义词库扩展
        for key, synonyms in self.KEYWORD_SYNONYMS.items():
            if keyword_lower in [s.lower() for s in synonyms] or keyword_lower == key.lower():
                result.update([s.lower() for s in synonyms])
        
        # 从类目系统扩展
        category = self.category_matcher.detect_category(keyword)
        if category:
            _, sub_id = category
            cat_keywords = self.category_matcher.get_category_keywords(sub_id)
            # 只添加短关键词（避免过度扩展）
            for kw in cat_keywords:
                if len(kw) <= 10:  # 只添加简短的关键词
                    result.add(kw.lower())
        
        return list(result)
    
    def _job_to_dict(self, job: Job) -> Dict[str, Any]:
        """将 Job 对象转换为字典"""
        return {
            "id": job.id,
            "title": job.title,
            "company": job.company,
            "city": flatten_city_values(job.city),
            "salary_min": job.salary_min,
            "salary_max": job.salary_max,
            "salary_raw": job.salary_raw,
            "description": job.description,
            "benefits": job.benefits,
            "company_intro": job.company_intro,
            "job_requirements": job.job_requirements,
            "job_responsibilities": job.job_responsibilities,
            "company_size": job.company_size,
            "company_industry": job.company_industry,
            "experience_required": normalize_experience(job.experience_required) or job.experience_required,
            "education_required": normalize_education(job.education_required) or job.education_required,
            "job_type": job.job_type,
            "is_remote": job.is_remote,
            "tags": job.tags,
            "skills": job.skills,
            "source": job.source,
            "url": job.url,
            "publisher_name": job.publisher_name,
            "pub_date": job.pub_date.isoformat() if job.pub_date else None,
            "contact_email": job.contact_email,
            "contact_wechat": job.contact_wechat,
            "application_url": job.application_url,
            "is_active": job.is_active,
            "created_at": job.created_at.isoformat() if job.created_at else None,
            "search_quality_score": job.search_quality_score,
        }


# 创建单例
job_ranking_service = JobRankingService()
