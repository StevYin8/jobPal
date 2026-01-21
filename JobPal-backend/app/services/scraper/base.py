"""
Base Scraper - Abstract base class for all job scrapers.

All scrapers must inherit from this class and implement the required methods.
This ensures consistent output format and error handling across all sources.
"""
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from datetime import datetime
from typing import List, Optional, Dict, Any
from loguru import logger


@dataclass
class JobItem:
    """
    Standardized job item representation.
    All scrapers must convert their source-specific data to this format.
    """
    # Required fields
    title: str  # Cleaned job title/position name
    company: str
    url: str
    source: str  # e.g., 'v2ex', 'boss', 'lagou'
    
    # Original title (before cleaning)
    raw_title: Optional[str] = None
    
    # Location
    city: Optional[str] = None  # Will be converted to list when saving to DB
    cities: List[str] = field(default_factory=list)  # Support multiple cities (max 5)
    district: Optional[str] = None
    
    # Salary
    salary_min: Optional[int] = None
    salary_max: Optional[int] = None
    salary_months: int = 12
    salary_raw: Optional[str] = None
    salary_currency: str = "CNY"  # 货币类型: CNY, USD, EUR等
    
    # Details
    description: Optional[str] = None
    benefits: Optional[str] = None
    
    # JD structured fields (parsed from description)
    company_intro: Optional[str] = None
    job_requirements: Optional[str] = None
    job_responsibilities: Optional[str] = None
    company_address: Optional[str] = None
    
    # Company info
    company_size: Optional[str] = None
    company_industry: Optional[str] = None
    company_stage: Optional[str] = None
    
    # Job attributes
    experience_required: Optional[str] = None
    education_required: Optional[str] = None
    job_type: str = "full-time"
    is_remote: bool = False
    remote_type: Optional[str] = None  # "远程", "后期远程", None
    
    # Tags
    tags: List[str] = field(default_factory=list)
    skills: List[str] = field(default_factory=list)
    
    # Source info
    source_id: Optional[str] = None
    publisher_name: Optional[str] = None
    publisher_title: Optional[str] = None
    pub_date: Optional[datetime] = None
    
    # Contact info
    contact_email: Optional[str] = None
    contact_phone: Optional[str] = None
    contact_wechat: Optional[str] = None
    contact_telegram: Optional[str] = None  # 新增
    contact_info: Optional[str] = None  # 综合联系方式字符串
    application_url: Optional[str] = None  # 官方投递链接
    application_link: Optional[str] = None  # 申请链接（别名）
    company_website: Optional[str] = None  # 公司网站
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert to dictionary for database insertion."""
        # Prepare cities list (max 5)
        cities_list = []
        if self.cities:
            cities_list = self.cities[:5]
        elif self.city:
            cities_list = [self.city]
        
        return {
            "title": self.title,
            "company": self.company,
            "url": self.url,
            "source": self.source,
            "city": cities_list if cities_list else None,  # Store as JSON array
            "district": self.district,
            "salary_min": self.salary_min,
            "salary_max": self.salary_max,
            "salary_months": self.salary_months,
            "salary_raw": self.salary_raw,
            "salary_currency": self.salary_currency,
            "description": self.description,
            "benefits": self.benefits,
            "company_intro": self.company_intro,
            "job_requirements": self.job_requirements,
            "job_responsibilities": self.job_responsibilities,
            "company_address": self.company_address,
            "company_size": self.company_size,
            "company_industry": self.company_industry,
            "company_stage": self.company_stage,
            "experience_required": self.experience_required,
            "education_required": self.education_required,
            "job_type": self.job_type,
            "is_remote": self.is_remote,
            "tags": self.tags,
            "skills": self.skills,
            "source_id": self.source_id,
            "publisher_name": self.publisher_name,
            "publisher_title": self.publisher_title,
            "pub_date": self.pub_date,
            "contact_email": self.contact_email,
            "contact_phone": self.contact_phone,
            "contact_wechat": self.contact_wechat,
            "application_url": self.application_url,
        }


class BaseScraper(ABC):
    """
    Abstract base class for job scrapers.
    
    Each scraper must implement:
    - fetch_job_list(): Get list of jobs from source
    - fetch_job_detail(): Get detailed info for a single job
    - parse_salary(): Parse salary string to min/max values
    """
    
    # Scraper metadata (override in subclasses)
    SOURCE_NAME: str = "unknown"
    SOURCE_URL: str = ""
    RATE_LIMIT: float = 1.0  # Requests per second
    
    def __init__(self, proxy_url: Optional[str] = None):
        """
        Initialize scraper.
        
        Args:
            proxy_url: Optional proxy URL (e.g., http://proxy.example.com:8080)
        """
        self.proxy_url = proxy_url
        self.session = None
        self._request_count = 0
        
    @abstractmethod
    async def fetch_job_list(
        self, 
        keyword: Optional[str] = None,
        city: Optional[str] = None,
        page: int = 1
    ) -> List[JobItem]:
        """
        Fetch a list of jobs from the source.
        
        Args:
            keyword: Search keyword (e.g., "Python", "后端")
            city: City filter (e.g., "北京", "上海")
            page: Page number for pagination
            
        Returns:
            List of JobItem objects (may not have full details)
        """
        pass
    
    @abstractmethod
    async def fetch_job_detail(self, job_url: str) -> Optional[JobItem]:
        """
        Fetch detailed information for a single job.
        
        Args:
            job_url: URL of the job posting
            
        Returns:
            JobItem with full details, or None if failed
        """
        pass
    
    @staticmethod
    def parse_salary(salary_str: Optional[str]) -> tuple[Optional[int], Optional[int], int]:
        """
        Parse salary string to (min, max, months).
        
        Examples:
            "15-25k" -> (15000, 25000, 12)
            "15-25k·14薪" -> (15000, 25000, 14)
            "20-40万/年" -> (16667, 33333, 12)  # 年薪转月薪
            "面议" -> (None, None, 12)
            "$50k-$80k" -> (50000, 80000, 12)
            
        Returns:
            Tuple of (salary_min, salary_max, salary_months)
            
        Note: All salaries are stored as monthly salary in CNY equivalent
        """
        if not salary_str:
            return None, None, 12
        
        import re
        from loguru import logger
        
        # Save original for logging
        original_str = salary_str
        
        # Default values
        salary_min = None
        salary_max = None
        months = 12
        is_annual = False
        
        # Clean up string
        salary_str = salary_str.strip()
        salary_str_lower = salary_str.lower()
        
        # Check for "面议" or similar
        if any(kw in salary_str_lower for kw in ['面议', 'negotiable', '待遇面议', '薪资面议']):
            return None, None, 12
        
        # Detect if it's annual salary (年薪)
        annual_keywords = ['年薪', '/年', '每年', 'annual', 'per year', 'per annum', 'yearly']
        if any(kw in salary_str_lower for kw in annual_keywords):
            is_annual = True
        
        # Extract months (14薪, 13薪, etc.)
        # Patterns: "14薪", "· 15", "·15", "x15", "* 15"
        months_match = re.search(r'[·•\*x×]\s*(\d+)(?:\s*薪)?', salary_str)
        if not months_match:
            months_match = re.search(r'(\d+)\s*薪', salary_str)
        
        if months_match:
            months = int(months_match.group(1))
            # Validate months (should be between 12-24)
            if 12 <= months <= 24:
                pass  # Valid
            else:
                months = 12  # Reset to default if invalid
        
        # Try to match patterns (in order of priority)
        
        # Pattern 1: K format with range "15-25k", "15k-25k", "15K-25K"
        k_pattern = re.search(r'(\d+(?:\.\d+)?)\s*[kK]?\s*[-~至到]\s*(\d+(?:\.\d+)?)\s*[kK]', salary_str_lower)
        if k_pattern:
            min_val = float(k_pattern.group(1))
            max_val = float(k_pattern.group(2))
            
            # Reject if values are 0 or negative
            if min_val <= 0 or max_val <= 0:
                return None, None, 12
            
            salary_min = int(min_val * 1000)
            salary_max = int(max_val * 1000)
        
        # Pattern 2: 万 format "1.5w-2.5w", "1.5万-2.5万", "20-40万"
        if not salary_min:
            w_pattern = re.search(r'(\d+(?:\.\d+)?)\s*[wW万]?\s*[-~至到]\s*(\d+(?:\.\d+)?)\s*[wW万]', salary_str)
            if w_pattern:
                min_val = float(w_pattern.group(1))
                max_val = float(w_pattern.group(2))
                
                # Reject if values are 0 or negative
                if min_val <= 0 or max_val <= 0:
                    return None, None, 12
                
                salary_min = int(min_val * 10000)
                salary_max = int(max_val * 10000)
        
        # Pattern 3: Single value "25k", "2.5w", "25K"
        if not salary_min:
            single_k = re.search(r'(\d+(?:\.\d+)?)\s*[kK]', salary_str_lower)
            if single_k:
                value = int(float(single_k.group(1)) * 1000)
                salary_min = salary_max = value
            else:
                single_w = re.search(r'(\d+(?:\.\d+)?)\s*[wW万]', salary_str)
                if single_w:
                    value = int(float(single_w.group(1)) * 10000)
                    salary_min = salary_max = value
        
        # Pattern 4: "起薪" format "15k起", "15k+", "15k以上"
        if not salary_min:
            起薪_pattern = re.search(r'(\d+(?:\.\d+)?)\s*[kK]\s*(?:起|以上|\+)', salary_str_lower)
            if 起薪_pattern:
                salary_min = int(float(起薪_pattern.group(1)) * 1000)
                salary_max = None  # No upper limit
        
        # Pattern 5: USD format "$50k-$80k", "$50-$80k"
        if not salary_min:
            usd_pattern = re.search(r'\$\s*(\d+(?:\.\d+)?)\s*[kK]?\s*[-~至到]\s*\$?\s*(\d+(?:\.\d+)?)\s*[kK]', salary_str)
            if usd_pattern:
                # Convert USD to CNY (approximate rate: 1 USD = 7 CNY)
                salary_min = int(float(usd_pattern.group(1)) * 1000 * 7)
                salary_max = int(float(usd_pattern.group(2)) * 1000 * 7)
                logger.debug(f"Converted USD salary: {original_str} -> {salary_min}-{salary_max} CNY")
        
        # If we found salary values, process them
        if salary_min or salary_max:
            # Convert annual salary to monthly
            if is_annual and salary_min and salary_max:
                salary_min = salary_min // 12
                salary_max = salary_max // 12
                logger.debug(f"Converted annual to monthly: {original_str} -> {salary_min}-{salary_max}")
            
            # Validate salary range
            if salary_min and salary_max:
                # Check if min > max (invalid)
                if salary_min > salary_max:
                    logger.warning(f"Invalid salary range (min > max): {original_str} -> {salary_min} > {salary_max}")
                    return None, None, 12
                
                # Check if salary is too low (< 1000)
                if salary_min < 1000 or salary_max < 1000:
                    logger.warning(f"Salary too low (< 1000): {original_str} -> {salary_min}-{salary_max}")
                    return None, None, 12
                
                # Check if monthly salary is unreasonably high (> 1,000,000)
                # This might indicate annual salary was not detected
                if salary_max > 1000000:
                    logger.warning(f"Monthly salary too high (> 1M, might be annual): {original_str} -> {salary_max}")
                    # Reject instead of auto-correcting (too risky)
                    return None, None, 12
                
                # Check if range is too wide (> 10x)
                if salary_max > salary_min * 10:
                    logger.warning(f"Salary range too wide (> 10x): {original_str} -> {salary_min}-{salary_max}")
                    return None, None, 12
        
        return salary_min, salary_max, months
    
    @staticmethod
    def extract_skills(text: str) -> List[str]:
        """
        Extract skill keywords from job description.
        
        Args:
            text: Job description or requirements text
            
        Returns:
            List of identified skills
        """
        if not text:
            return []
        
        # Common tech skills to look for
        skill_keywords = [
            # Languages
            "python", "java", "javascript", "typescript", "go", "golang", "rust",
            "c++", "c#", "php", "ruby", "swift", "kotlin", "scala", "r语言",
            # Frontend
            "react", "vue", "angular", "next.js", "nuxt", "webpack", "vite",
            "html", "css", "sass", "less", "tailwind", "bootstrap",
            # Backend
            "django", "flask", "fastapi", "spring", "springboot", "nodejs", "express",
            "gin", "beego", "laravel", "rails",
            # Database
            "mysql", "postgresql", "mongodb", "redis", "elasticsearch", "kafka",
            "oracle", "sql server", "sqlite", "neo4j", "clickhouse",
            # Cloud & DevOps
            "docker", "kubernetes", "k8s", "aws", "阿里云", "腾讯云", "azure", "gcp",
            "jenkins", "gitlab", "ci/cd", "terraform", "ansible",
            # AI/ML
            "机器学习", "深度学习", "tensorflow", "pytorch", "nlp", "cv", "llm",
            "大模型", "gpt", "bert", "transformer",
            # Other
            "linux", "git", "agile", "scrum", "微服务", "分布式", "高并发",
            "restful", "graphql", "grpc", "消息队列", "缓存",
        ]
        
        text_lower = text.lower()
        found_skills = []
        
        for skill in skill_keywords:
            if skill in text_lower:
                # Capitalize properly
                if skill in ["python", "java", "go", "rust", "php", "ruby", "swift", "kotlin", "scala"]:
                    found_skills.append(skill.capitalize())
                elif skill in ["javascript", "typescript"]:
                    found_skills.append(skill[0].upper() + skill[1:4] + skill[4].upper() + skill[5:])
                elif skill in ["mysql", "postgresql", "mongodb", "redis", "elasticsearch", "neo4j", "clickhouse"]:
                    found_skills.append(skill.upper() if len(skill) <= 5 else skill.capitalize())
                elif skill in ["aws", "gcp", "nlp", "cv", "llm", "sql server", "ci/cd", "k8s", "gpt"]:
                    found_skills.append(skill.upper())
                else:
                    found_skills.append(skill.capitalize() if skill[0].isalpha() else skill)
        
        # Remove duplicates while preserving order
        seen = set()
        result = []
        for skill in found_skills:
            skill_lower = skill.lower()
            if skill_lower not in seen:
                seen.add(skill_lower)
                result.append(skill)
        
        return result
    
    async def close(self):
        """Close any open connections. Override if needed."""
        pass
    
    def __repr__(self):
        return f"<{self.__class__.__name__}(source={self.SOURCE_NAME})>"

