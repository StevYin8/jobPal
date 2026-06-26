"""Resume parsing helpers for keeping career profiles in sync."""
from __future__ import annotations

import json
import re
import unicodedata
import zipfile
from datetime import date, datetime
from io import BytesIO
from typing import Iterable, Optional
from xml.etree import ElementTree

from loguru import logger

from app.models.user import User
from app.models.user_sync import UserResume
from app.schemas.career_profile import CareerProfile, Education, Experience, Project, Skill


TECH_KEYWORDS = [
    "Python",
    "Java",
    "JavaScript",
    "TypeScript",
    "C++",
    "C#",
    "Go",
    "Rust",
    "Swift",
    "Kotlin",
    "SQL",
    "React",
    "Vue",
    "Angular",
    "Node.js",
    "Spring",
    "Django",
    "Flask",
    "FastAPI",
    "Linux",
    "Docker",
    "Kubernetes",
    "AWS",
    "GCP",
    "Azure",
    "MySQL",
    "PostgreSQL",
    "Redis",
    "MongoDB",
    "TensorFlow",
    "PyTorch",
    "LangChain",
    "Hugging Face",
    "Transformers",
    "Transformer",
    "BERT",
    "Ollama",
    "Doubao",
    "K8s",
    "SpringBoot",
    "MyBatis",
    "Maven",
    "JUnit",
    "Mockito",
    "Hibernate",
    "Hadoop",
    "HDFS",
    "Spark",
    "ClickHouse",
    "ClickHous",
    "Git",
    "Tomcat",
    "DNS",
    "SSL",
    "RESTful API",
    "Microsoft SQL Server",
    "QMQ",
    "机器学习",
    "深度学习",
    "数据分析",
    "产品设计",
    "项目管理",
]

SECTION_ALIASES = {
    "education": ["教育经历", "教育背景", "教育", "Education", "Academic Background"],
    "experience": ["工作经历", "工作经验", "实习经历", "实习经验", "职业经历", "Experience", "Work Experience", "Professional Experience", "Internship Experience"],
    "project": ["项目经历", "项目经验", "项目", "Projects", "Project Experience"],
    "skills": ["技能", "专业技能", "技术技能", "技能清单", "Skills", "Technical Skills"],
    "summary": ["个人简介", "自我评价", "Profile", "Summary", "Objective"],
}

PDF_CJK_RADICAL_TRANSLATION = str.maketrans(
    {
        "⻄": "西",
        "⻓": "长",
        "⻚": "页",
    }
)

SECTION_BOUNDARY_HEADERS = [
    "Academic Background",
    "Professional Experience",
    "Internship Experience",
    "Project Experience",
    "Technical Skills",
    "Work Experience",
    "教育经历",
    "教育背景",
    "工作经历",
    "工作经验",
    "实习经历",
    "实习经验",
    "职业经历",
    "项目经历",
    "项目经验",
    "专业技能",
    "技术技能",
    "技能清单",
    "个人简介",
    "自我评价",
    "Education",
    "Experience",
    "Projects",
    "Profile",
    "Summary",
    "Objective",
]


def calculate_profile_completeness(profile: CareerProfile) -> int:
    """Calculate profile completeness without job intention fields."""
    score = 0

    if profile.headline:
        score += 5
    if profile.location:
        score += 5
    if profile.years_of_experience and profile.years_of_experience > 0:
        score += 5

    if profile.skills:
        score += min(20, len(profile.skills) * 4)
    if profile.educations:
        score += 20
    if profile.experiences:
        score += min(30, len(profile.experiences) * 15)
    if profile.projects:
        score += min(10, len(profile.projects) * 5)

    return min(score, 100)


def extract_resume_text(data: bytes, filename: str, content_type: str = "") -> str:
    """Best-effort text extraction without requiring network or AI services."""
    ext = _extension(filename)
    if ext in {".txt", ".md"}:
        return _decode_text(data)
    if ext == ".docx":
        return _extract_docx_text(data)
    if ext == ".pdf":
        return _extract_pdf_text(data)
    if ext == ".doc":
        return _decode_text(data)
    if content_type.startswith("text/"):
        return _decode_text(data)
    return ""


def build_resume_tags(is_default: bool, language: Optional[str]) -> list[str]:
    tags: list[str] = []
    if is_default:
        tags.append("默认")
    if language == "en":
        tags.append("英文简历")
    elif language == "bilingual":
        tags.append("中英文简历")
    elif language == "zh":
        tags.append("中文简历")
    return tags


def detect_resume_language(text: str, filename: str = "") -> str:
    sample = f"{filename}\n{text or ''}"[:12000]
    cjk_count = len(re.findall(r"[\u4e00-\u9fff]", sample))
    latin_words = len(re.findall(r"\b[A-Za-z][A-Za-z+\-.#]{1,}\b", sample))
    english_markers = len(re.findall(r"\b(resume|education|experience|skills|project|summary|university|engineer)\b", sample, re.I))
    chinese_markers = len(re.findall(r"(简历|教育|经历|技能|项目|大学|工程师|求职)", sample))

    if cjk_count >= 20 and latin_words >= 25 and english_markers:
        return "bilingual"
    if latin_words >= max(20, cjk_count * 2) or (english_markers >= 2 and cjk_count < 20):
        return "en"
    if cjk_count >= 8 or chinese_markers:
        return "zh"
    return "unknown"


def sync_career_profile_from_resume(user: User, resume: UserResume, resume_text: str) -> tuple[bool, CareerProfile]:
    """Merge parsed resume data into the user's online career profile."""
    existing = _load_profile(user.career_profile_data)
    parsed = parse_resume_profile(resume_text)
    merged = _merge_profiles(existing, parsed)

    changed = merged.model_dump(mode="json") != existing.model_dump(mode="json")
    merged.updated_at = datetime.utcnow()
    merged.completeness = calculate_profile_completeness(merged)
    if changed:
        user.career_profile_data = merged.model_dump_json(exclude_none=False)
        user.updated_at = datetime.utcnow()
        resume.last_updated = datetime.utcnow()
    return changed, merged


def overwrite_career_profile_from_resume(user: User, resume: UserResume, resume_text: str) -> tuple[bool, CareerProfile]:
    """Replace the user's career profile with data parsed from a resume."""
    existing = _load_profile(user.career_profile_data)
    parsed = parse_resume_profile(resume_text)

    now = datetime.utcnow()
    parsed.updated_at = now
    parsed.completeness = calculate_profile_completeness(parsed)
    changed = parsed.model_dump(mode="json") != existing.model_dump(mode="json")

    user.career_profile_data = parsed.model_dump_json(exclude_none=False)
    user.updated_at = now
    resume.profile_synced_at = now
    resume.last_updated = now
    resume.updated_at = now
    return changed, parsed


def parse_resume_profile(text: str) -> CareerProfile:
    cleaned = _normalize_text(text)
    lines = [line.strip(" -•\t") for line in cleaned.splitlines() if line.strip(" -•\t")]
    sections = _split_sections(lines)

    location = _infer_location(cleaned)
    skills = [Skill(name=name, level=3, category=_skill_category(name)) for name in _extract_skills(cleaned, sections.get("skills"))]
    educations = _extract_educations(sections.get("education") or lines)
    experiences = _extract_experiences(sections.get("experience") or lines)
    projects = _extract_projects(sections.get("project") or [])
    languages = _extract_languages(cleaned)
    headline = _infer_headline(lines, experiences)
    years = _infer_years_of_experience(cleaned)
    if years is None:
        years = _infer_years_from_experiences(experiences)

    profile = CareerProfile(
        headline=headline,
        bio=None,
        location=location,
        years_of_experience=years,
        skills=skills,
        educations=educations,
        experiences=experiences,
        projects=projects,
        languages=languages or None,
    )
    profile.completeness = calculate_profile_completeness(profile)
    profile.updated_at = datetime.utcnow()
    return profile


def _load_profile(raw: Optional[str]) -> CareerProfile:
    if not raw:
        return CareerProfile()
    try:
        return CareerProfile(**json.loads(raw))
    except Exception as exc:
        logger.warning("[RESUME_PROFILE_SYNC] career_profile_parse_failed | err={}", exc)
        return CareerProfile()


def _merge_profiles(existing: CareerProfile, parsed: CareerProfile) -> CareerProfile:
    merged = existing.model_copy(deep=True)
    for field in ("headline", "location", "years_of_experience", "languages"):
        if _is_empty(getattr(merged, field)) and not _is_empty(getattr(parsed, field)):
            setattr(merged, field, getattr(parsed, field))

    merged.skills = _merge_named_items(merged.skills or [], parsed.skills or [], "name")
    merged.educations = _merge_named_items(merged.educations or [], parsed.educations or [], "school")
    merged.experiences = _merge_named_items(merged.experiences or [], parsed.experiences or [], "company")
    merged.projects = _merge_named_items(merged.projects or [], parsed.projects or [], "name")
    return merged


def _merge_named_items(existing: list, parsed: list, attr: str) -> list:
    seen = {str(getattr(item, attr, "")).strip().lower() for item in existing if getattr(item, attr, "")}
    merged = list(existing)
    for item in parsed:
        key = str(getattr(item, attr, "")).strip().lower()
        if key and key not in seen:
            merged.append(item)
            seen.add(key)
    return merged


def _is_empty(value) -> bool:
    return value is None or value == "" or value == [] or value == {} or value == 0


def _extension(filename: str) -> str:
    match = re.search(r"(\.[A-Za-z0-9]+)$", filename or "")
    return match.group(1).lower() if match else ""


def _decode_text(data: bytes) -> str:
    for encoding in ("utf-8", "utf-8-sig", "gb18030", "gbk", "latin-1"):
        try:
            text = data.decode(encoding)
            printable = sum(1 for char in text if char.isprintable() or char.isspace())
            if text and printable / max(1, len(text)) > 0.78:
                return text
        except UnicodeDecodeError:
            continue
    return ""


def _extract_docx_text(data: bytes) -> str:
    try:
        with zipfile.ZipFile(BytesIO(data)) as archive:
            xml = archive.read("word/document.xml")
        root = ElementTree.fromstring(xml)
        texts = [node.text for node in root.iter() if node.tag.endswith("}t") and node.text]
        return "\n".join(texts)
    except Exception as exc:
        logger.info("[RESUME_PROFILE_SYNC] docx_extract_failed | err={}", exc)
        return ""


def _extract_pdf_text(data: bytes) -> str:
    try:
        from pypdf import PdfReader  # type: ignore

        reader = PdfReader(BytesIO(data))
        return "\n".join(page.extract_text() or "" for page in reader.pages)
    except Exception:
        pass
    try:
        from PyPDF2 import PdfReader  # type: ignore

        reader = PdfReader(BytesIO(data))
        return "\n".join(page.extract_text() or "" for page in reader.pages)
    except Exception:
        pass

    decoded = _decode_text(data)
    chunks = re.findall(r"\(([^()]{2,200})\)\s*Tj", decoded)
    chunks.extend(re.findall(r"<([0-9A-Fa-f]{4,})>\s*Tj", decoded))
    text_parts = []
    for chunk in chunks[:800]:
        if re.fullmatch(r"[0-9A-Fa-f]+", chunk) and len(chunk) % 4 == 0:
            try:
                text_parts.append(bytes.fromhex(chunk).decode("utf-16-be", errors="ignore"))
            except ValueError:
                continue
        else:
            text_parts.append(chunk.replace(r"\(", "(").replace(r"\)", ")"))
    return "\n".join(text_parts)


def _normalize_text(text: str) -> str:
    text = unicodedata.normalize("NFKC", text or "").translate(PDF_CJK_RADICAL_TRANSLATION)
    text = text.replace("\u00a0", " ").replace("\u2028", "\n")
    text = re.sub(r"\r\n?", "\n", text)
    text = _restore_resume_line_breaks(text)
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()


def _restore_resume_line_breaks(text: str) -> str:
    for header in sorted(SECTION_BOUNDARY_HEADERS, key=len, reverse=True):
        text = re.sub(rf"\s*{re.escape(header)}\s*", f"\n{header}\n", text, flags=re.I)
    text = re.sub(r"\s*(技能)\s*(?=[•●▪◦])", r"\n\1\n", text)
    text = re.sub(r"\s*([•●▪◦])\s*", r"\n\1", text)

    role_pattern = r"(?:软件开发工程师|自动化工程师|后端开发工程师|Java 开发工程师|Python 开发工程师|工程师|开发|产品经理|设计师|运营|分析师|研究员|实习生|顾问|算法|测试|前端|后端|全栈|客户端|服务端|架构师|负责人|主管|Engineer|Developer|Manager|Designer|Analyst|Intern|Consultant|Architect|Lead|Specialist)"
    company_start = r"(?:[\u4e00-\u9fffA-Za-z0-9 .&-]{2,50}(?:公司|集团|科技|网络|有限公司|研究所|实验室)|Alarm\.com|中软国际)"
    school_start = r"(?:[\u4e00-\u9fffA-Za-z .&-]{2,60}(?:大学|学院|商学院|University|College|Institute|School))"
    project_start = r"(?:[\u4e00-\u9fffA-Za-z0-9 .&+-]{2,70}(?:项目|平台|系统|小程序|Agent))"
    date_point = r"(?:19|20)\d{2}\s*(?:(?:[./-]|年)\s*(?:1[0-2]|0?[1-9])\s*月?)?"
    date_range = rf"(?:{date_point}\s*(?:-|–|—|至|到|~|～)\s*(?:至今|现在|Present|Current|{date_point})|{date_point})"

    text = re.sub(
        rf"({school_start}[^\n]{{0,80}}?{date_range})",
        r"\n\1\n",
        text,
        flags=re.I,
    )
    text = re.sub(
        rf"({company_start}\s*(?:[\(（][^）)]{{1,30}}[\)）])?\s*{role_pattern}\s*{date_range})",
        r"\n\1\n",
        text,
        flags=re.I,
    )
    text = re.sub(
        rf"({project_start}\s*{date_range})",
        r"\n\1\n",
        text,
        flags=re.I,
    )
    return text


def _split_sections(lines: list[str]) -> dict[str, list[str]]:
    sections: dict[str, list[str]] = {}
    current: Optional[str] = None
    for line in lines:
        matched, inline_content = _section_match(line)
        if matched:
            current = matched
            sections.setdefault(current, [])
            if inline_content:
                sections[current].append(inline_content)
            continue
        if current:
            sections[current].append(line)
    return sections


def _section_key(line: str) -> Optional[str]:
    matched, _ = _section_match(line)
    return matched


def _section_match(line: str) -> tuple[Optional[str], Optional[str]]:
    raw = line.strip()
    compact = raw.strip(":：").lower()
    if len(compact) > 48:
        return None, None
    for key, aliases in SECTION_ALIASES.items():
        for alias in aliases:
            alias_lower = alias.lower()
            if compact == alias_lower:
                return key, None
            for separator in (":", "："):
                prefix = f"{alias_lower}{separator}"
                if raw.lower().startswith(prefix):
                    inline = raw[len(alias) + 1 :].strip()
                    return key, inline or None
    return None, None


def _infer_headline(lines: list[str], experiences: Optional[list[Experience]] = None) -> Optional[str]:
    for experience in experiences or []:
        position = (experience.position or "").strip()
        if position and position != "未识别职位":
            return position[:128]

    title_pattern = re.compile(r"(工程师|开发|产品经理|设计师|运营|分析师|研究员|Engineer|Developer|Manager|Designer|Analyst)", re.I)
    for line in lines[:18]:
        if _looks_like_contact(line) or _section_key(line) or _looks_like_education_line(line):
            continue
        if title_pattern.search(line) and len(line) <= 90:
            return line
    for line in lines[:8]:
        if not _looks_like_contact(line) and not _section_key(line) and not _looks_like_education_line(line) and 4 <= len(line) <= 64:
            return line
    return None


def _infer_bio(lines: Iterable[str]) -> Optional[str]:
    for line in lines:
        if (
            _looks_like_contact(line)
            or _section_key(line)
            or _looks_like_education_line(line)
            or _looks_like_profile_entry_start(line, "experience")
            or _looks_like_profile_entry_start(line, "project")
        ):
            continue
        cleaned = line.strip(" -•●▪◦\t")
        if 24 <= len(cleaned) <= 260:
            return cleaned
    return None


def _looks_like_contact(line: str) -> bool:
    return bool(re.search(r"(@|https?://|github\.com|linkedin\.com|\b1[3-9]\d{9}\b|\b\d{3}[- ]?\d{3,})", line, re.I))


def _infer_location(text: str) -> Optional[str]:
    cities = ["北京", "上海", "广州", "深圳", "杭州", "成都", "南京", "武汉", "西安", "苏州", "重庆", "天津", "Remote", "Singapore", "Hong Kong"]
    for city in cities:
        if re.search(re.escape(city), text, re.I):
            return city
    match = re.search(r"(Location|所在地|现居地|城市)[:：]\s*([A-Za-z\u4e00-\u9fff ,，-]{2,40})", text, re.I)
    return match.group(2).strip() if match else None


def _infer_years_of_experience(text: str) -> Optional[int]:
    patterns = [
        r"(\d{1,2})\s*(?:年|years?)\s*(?:工作)?(?:经验|experience)",
        r"(?:经验|experience)[:：]?\s*(\d{1,2})\s*(?:年|years?)",
    ]
    for pattern in patterns:
        match = re.search(pattern, text, re.I)
        if match:
            return min(int(match.group(1)), 60)
    return None


def _infer_years_from_experiences(experiences: Optional[list[Experience]], today: Optional[date] = None) -> Optional[int]:
    as_of = today or date.today()
    as_of_index = _month_index(as_of.year, as_of.month)
    intervals: list[tuple[int, int]] = []

    for experience in experiences or []:
        start = _parse_year_month(experience.start_date)
        if not start:
            continue
        start_index = _month_index(*start)

        end = _parse_year_month(experience.end_date)
        if experience.is_current:
            end_index = as_of_index
        elif end:
            end_index = _month_index(*end)
        else:
            end_index = start_index

        if end_index >= start_index:
            intervals.append((start_index, end_index))

    if not intervals:
        return None

    merged: list[tuple[int, int]] = []
    for start_index, end_index in sorted(intervals):
        if not merged or start_index > merged[-1][1] + 1:
            merged.append((start_index, end_index))
        else:
            merged[-1] = (merged[-1][0], max(merged[-1][1], end_index))

    total_months = sum(end_index - start_index + 1 for start_index, end_index in merged)
    if total_months <= 0:
        return None

    return min((total_months + 6) // 12, 60)


def _parse_year_month(value: Optional[str]) -> Optional[tuple[int, int]]:
    match = re.match(r"^\s*((?:19|20)\d{2})-(0?[1-9]|1[0-2])\s*$", value or "")
    if not match:
        return None
    return int(match.group(1)), int(match.group(2))


def _month_index(year: int, month: int) -> int:
    return year * 12 + month


def _extract_skills(text: str, skill_lines: Optional[list[str]]) -> list[str]:
    found: list[str] = []
    source = _normalize_skill_source("\n".join(skill_lines or []) or text)
    for keyword in TECH_KEYWORDS:
        if re.search(rf"(?<![A-Za-z0-9+#]){re.escape(keyword)}(?![A-Za-z0-9+#])", source, re.I):
            found.append(keyword)
    if skill_lines:
        tokens = re.split(r"[,，、/|;；\n]", source)
        for token in tokens:
            token = _clean_skill_token(token)
            if 2 <= len(token) <= 32 and not re.search(r"(熟悉|掌握|了解|responsible|experience)", token, re.I):
                found.append(token)
    return _unique(found)[:32]


def _skill_category(name: str) -> Optional[str]:
    if name in {"Python", "Java", "JavaScript", "TypeScript", "C++", "C#", "Go", "Rust", "Swift", "Kotlin", "SQL"}:
        return "language"
    if name in {"React", "Vue", "Angular", "Spring", "Django", "Flask", "FastAPI"}:
        return "framework"
    if name in {"Linux", "Docker", "Kubernetes", "AWS", "GCP", "Azure", "MySQL", "PostgreSQL", "Redis", "MongoDB"}:
        return "tool"
    return None


def _extract_educations(lines: list[str]) -> list[Education]:
    results: list[Education] = []
    degree_pattern = r"(博士|硕士|本科|学士|大专|PhD|Doctor|Master|Bachelor|B\.S\.|M\.S\.)"
    school_pattern = r"([\u4e00-\u9fffA-Za-z .&-]{2,60}(?:大学|学院|University|College|Institute|School))"
    for index, chunk in enumerate(_chunk_profile_entries(lines, kind="education")):
        text = " ".join(chunk)
        school = re.search(school_pattern, text, re.I)
        degree = re.search(degree_pattern, text, re.I)
        if not school and not degree:
            continue

        first_line = _first_nonempty(chunk)
        major = _extract_major(text) or _infer_major_from_education_chunk(chunk, school.group(1) if school else "", degree.group(1) if degree else "")
        results.append(
            Education(
                id=f"edu-{index + 1}",
                school=(school.group(1).strip() if school else first_line[:60].strip()),
                major=major,
                degree=_normalize_degree(degree.group(1)) if degree else None,
                start_date=_extract_first_date(text),
                end_date=_extract_last_date(text),
                is_current=_has_current_date_range(text),
                description=_clean_entry_description(chunk, kind="education"),
            )
        )
    return _dedupe_profile_items(results, key=lambda item: f"{item.school}|{item.major or ''}|{item.start_date or ''}")


def _extract_experiences(lines: list[str]) -> list[Experience]:
    results: list[Experience] = []
    role_pattern = r"((?:高级)?(?:软件开发工程师|自动化工程师|后端开发工程师|Java 开发工程师|Python 开发工程师|工程师|开发|产品经理|设计师|运营|分析师|研究员|实习生|顾问|算法|测试|前端|后端|全栈|客户端|服务端|架构师|负责人|主管|Engineer|Developer|Manager|Designer|Analyst|Intern|Consultant|Architect|Lead|Specialist))"
    company_pattern = r"([\u4e00-\u9fffA-Za-z0-9 .&-]{2,50}(?:公司|集团|科技|网络|有限公司|研究所|实验室|Inc\.?|Ltd\.?|LLC|Technology|Group))"
    for index, chunk in enumerate(_chunk_profile_entries(lines, kind="experience")):
        text = " ".join(chunk)
        role = re.search(role_pattern, text, re.I)
        company = re.search(company_pattern, _strip_date_ranges(text), re.I)
        first_line = _first_nonempty(chunk)
        second_line = _first_nonempty(chunk[1:])

        company_name = _clean_company_name(company.group(1)) if company else _infer_company_from_experience_chunk(chunk, role.group(0) if role else "")
        position = _infer_position_from_experience_chunk(chunk, company_name) or (_clean_position(role.group(0)) if role else "")

        if not company_name and not position:
            continue
        results.append(
            Experience(
                id=f"exp-{index + 1}",
                company=(company_name or first_line[:50].strip()),
                position=(position or second_line[:50].strip() or "未识别职位"),
                start_date=_extract_first_date(text),
                end_date=_extract_last_date(text),
                is_current=_has_current_date_range(text),
                description=_clean_entry_description(chunk, kind="experience"),
            )
        )
    return _dedupe_profile_items(results, key=lambda item: f"{item.company}|{item.position}|{item.start_date or ''}")


def _extract_projects(lines: list[str]) -> list[Project]:
    results: list[Project] = []
    for index, chunk in enumerate(_chunk_profile_entries(lines, kind="project")):
        text = " ".join(chunk)
        if len(text) < 8:
            continue
        if not re.search(r"(项目|平台|系统|小程序|Agent|App|Application|System|Platform)", text, re.I):
            continue
        first_line = _first_nonempty(chunk)
        name = _strip_date_ranges(first_line).strip(" ,，;；|-/·")
        if not name:
            name = first_line[:60]
        highlights = _extract_bullets(chunk)
        description = "\n".join(
            line.strip(" -•●▪◦\t")
            for line in chunk[1:]
            if line.strip(" -•●▪◦\t") and not re.match(r"^[•●▪◦-]", line.strip())
        )
        results.append(
            Project(
                id=f"project-{index + 1}",
                name=name[:60],
                start_date=_extract_first_date(text),
                end_date=_extract_last_date(text),
                description=description or "\n".join(chunk),
                highlights=highlights or None,
                tech_stack=[skill for skill in _extract_skills(text, None)[:8]],
            )
        )
    return results


def _chunk_profile_entries(lines: list[str], kind: str) -> list[list[str]]:
    chunks: list[list[str]] = []
    current: list[str] = []

    for raw in lines:
        line = raw.strip(" -•\t")
        if not line:
            continue
        starts_new = _looks_like_profile_entry_start(line, kind)
        if (
            kind == "education"
            and starts_new
            and current
            and _has_profile_date(line)
            and not _has_profile_date(" ".join(current))
            and any(_looks_like_education_line(item) for item in current)
        ):
            starts_new = False
        if starts_new and current:
            chunks.append(current)
            current = [line]
        else:
            current.append(line)

    if current:
        chunks.append(current)
    return chunks


def _clean_entry_description(chunk: list[str], kind: str) -> Optional[str]:
    lines: list[str] = []
    first_line_seen = False
    in_leading_metadata = True
    for raw in chunk:
        line = raw.strip()
        if not line:
            continue
        if kind == "education" and in_leading_metadata and _looks_like_education_metadata_line(line):
            continue
        in_leading_metadata = False
        if not first_line_seen:
            first_line_seen = True
            if _looks_like_structured_entry_heading(line, kind):
                continue
        lines.append(line)

    description = "\n".join(lines).strip()
    return description or None


def _looks_like_structured_entry_heading(line: str, kind: str) -> bool:
    if not _has_profile_date(line):
        return False
    return _looks_like_profile_entry_start(line, kind)


def _looks_like_education_metadata_line(line: str) -> bool:
    if re.match(r"^[•●▪◦-]", line.strip()):
        return False
    if _looks_like_education_line(line):
        return True
    if _has_profile_date(line) and len(line) <= 120 and not re.search(r"(获得|荣誉|奖学金|发表|研究|课程|担任|负责|参与)", line):
        return True
    return False


def _looks_like_profile_entry_start(line: str, kind: str) -> bool:
    has_date = _has_profile_date(line)
    if kind == "education":
        has_entity = bool(re.search(r"(大学|学院|University|College|Institute|School|博士|硕士|本科|Bachelor|Master|PhD)", line, re.I))
    elif kind == "experience":
        has_entity = bool(re.search(r"(公司|集团|科技|网络|有限公司|研究所|实验室|Inc\.?|Ltd\.?|LLC|Technology|Group)", line, re.I))
        detail_verbs = bool(re.search(r"(负责|参与|主导|完成|持续|深度|搭建|优化|提升|实现|开发了|设计并|使用|利用|implemented|built|responsible)", line, re.I))
        return has_date or (has_entity and len(line) <= 100 and not detail_verbs)
    else:
        has_entity = bool(re.search(r"(项目|平台|系统|小程序|Agent|App|Application|System|Platform)", line, re.I))
        detail_verbs = bool(re.search(r"(负责|参与|主导|设计|开发|实现|使用|利用|提升|优化|部署|调用|收集|清洗|训练|验证|帮助|implemented|built|responsible)", line, re.I))
        return has_date or (has_entity and len(line) <= 80 and not detail_verbs)
    return has_date or has_entity


def _has_profile_date(line: str) -> bool:
    return bool(re.search(r"(20\d{2}|19\d{2})[./年-]?\s*(1[0-2]|0?[1-9])?", line))


def _has_current_date_range(text: str) -> bool:
    return bool(
        re.search(r"(?:-|–|—|到|~|～)\s*(?:至今|现在|Present|Current)", text, re.I)
        or re.search(r"至\s*今", text)
        or re.search(r"\b(?:Present|Current)\b", text, re.I)
    )


def _first_nonempty(lines: Iterable[str]) -> str:
    for line in lines:
        value = line.strip(" -•\t")
        if value:
            return value
    return ""


def _infer_major_from_education_chunk(chunk: list[str], school: str, degree: str) -> Optional[str]:
    ignored = [school, degree, "教育经历", "教育背景", "Education"]
    for line in chunk:
        candidate = line
        for value in ignored:
            if value:
                candidate = candidate.replace(value, "")
        candidate = _strip_date_ranges(candidate)
        candidate = re.sub(r"GPA[:：]?\s*[\d.]+/\d(?:\.\d)?", " ", candidate, flags=re.I)
        candidate = re.sub(r"\d{2,3}/100.*", " ", candidate)
        candidate = re.sub(r"[\(（][^)）]{1,20}[\)）]", " ", candidate)
        candidate = candidate.strip(" ,，;；|-/·")
        if 2 <= len(candidate) <= 40 and not re.search(r"(大学|学院|University|College|Institute|School)", candidate, re.I):
            return candidate
    return None


def _infer_company_from_experience_chunk(chunk: list[str], role: str) -> str:
    for line in chunk[:3]:
        candidate = line.replace(role, "") if role else line
        candidate = _strip_date_ranges(candidate)
        candidate = _strip_inline_location(candidate)
        candidate = _clean_company_name(candidate)
        if 2 <= len(candidate) <= 50 and not re.search(r"(负责|参与|主导|搭建|优化|implemented|built|responsible)", candidate, re.I):
            return candidate
    return ""


def _infer_position_from_experience_chunk(chunk: list[str], company: str) -> str:
    for line in chunk[:4]:
        candidate = line.replace(company, "") if company else line
        candidate = _strip_date_ranges(candidate)
        candidate = _strip_inline_location(candidate)
        candidate = candidate.strip(" ,，;；|-/·")
        if 2 <= len(candidate) <= 50 and not re.search(r"(负责|参与|主导|搭建|优化|implemented|built|responsible)", candidate, re.I):
            return candidate
    return ""


def _clean_position(value: str) -> str:
    return re.sub(r"^(高级)?", lambda m: m.group(0), value).strip()


def _strip_date_ranges(value: str) -> str:
    year_month = r"(?:20\d{2}|19\d{2})(?:\s*(?:[./-]|年)\s*(?:1[0-2]|0?[1-9])\s*月?)?"
    value = re.sub(
        rf"{year_month}\s*(?:-|–|—|至|到|~|～)\s*(?:至今|现在|Present|Current|{year_month})",
        " ",
        value,
        flags=re.I,
    )
    value = re.sub(year_month, " ", value)
    return value


def _strip_inline_location(value: str) -> str:
    return re.sub(r"[\(（][A-Za-z\u4e00-\u9fff\s,，.-]{1,30}[\)）]", " ", value)


def _clean_company_name(value: str) -> str:
    cleaned = _strip_inline_location(value or "")
    cleaned = re.sub(r"^.*(?:工作经验|实习经验|工作经历|实习经历|职业经历)", "", cleaned)
    if re.search(r"(实现|完成|负责|参与|主导|搭建|优化|提升|开发|设计)", cleaned):
        cleaned = re.sub(r"^.*(?:实现|完成|负责|参与|主导|搭建|优化|提升|开发|设计)", "", cleaned)
    return cleaned.strip(" ,，;；|-/·")


def _looks_like_education_line(line: str) -> bool:
    return bool(re.search(r"(大学|学院|University|College|Institute|School|GPA|本科|硕士|博士|Bachelor|Master|PhD)", line, re.I))


def _normalize_skill_source(source: str) -> str:
    return re.sub(r"[•●▪◦]\s*", "\n", source or "")


def _clean_skill_token(token: str) -> str:
    token = token.strip(" .:：•●▪◦-\t")
    token = re.sub(r"^(?:编程技能|大模型技术|技术工具|专业技能|技术技能|技能|Tools?|Languages?|Frameworks?)[:：]\s*", "", token, flags=re.I)
    return token.strip(" .:：•●▪◦-\t")


def _extract_bullets(lines: list[str]) -> list[str]:
    bullets = []
    for line in lines:
        if re.match(r"^\s*[•●▪◦-]", line):
            value = line.strip(" •●▪◦-\t")
            if value:
                bullets.append(value)
    return bullets


def _dedupe_profile_items(items: list, key) -> list:
    seen = set()
    result = []
    for item in items:
        item_key = key(item).strip().lower()
        if item_key in seen:
            continue
        seen.add(item_key)
        result.append(item)
    return result


def _extract_languages(text: str) -> list[str]:
    results = []
    if re.search(r"(英语|English|CET-?6|IELTS|TOEFL)", text, re.I):
        results.append("English")
    if re.search(r"(中文|Mandarin|Chinese)", text, re.I):
        results.append("Chinese")
    return results


def _extract_major(line: str) -> Optional[str]:
    match = re.search(r"(专业|Major)[:：]?\s*([\u4e00-\u9fffA-Za-z /&-]{2,40})", line, re.I)
    return match.group(2).strip() if match else None


def _normalize_degree(value: str) -> str:
    value_lower = value.lower()
    if "博士" in value or "phd" in value_lower or "doctor" in value_lower:
        return "phd"
    if "硕士" in value or "master" in value_lower or "m.s" in value_lower:
        return "master"
    if "本科" in value or "学士" in value or "bachelor" in value_lower or "b.s" in value_lower:
        return "bachelor"
    if "大专" in value:
        return "associate"
    return value


def _extract_first_date(line: str) -> Optional[str]:
    dates = _extract_dates(line)
    return dates[0] if dates else None


def _extract_last_date(line: str) -> Optional[str]:
    dates = _extract_dates(line)
    return dates[-1] if len(dates) > 1 else None


def _extract_dates(line: str) -> list[str]:
    dates = []
    for year, month in re.findall(r"(20\d{2}|19\d{2})[./年-]?\s*(1[0-2]|0?[1-9])?", line):
        dates.append(f"{year}-{month.zfill(2) if month else '01'}")
    return dates[:2]


def _unique(items: Iterable[str]) -> list[str]:
    seen = set()
    result = []
    for item in items:
        key = item.strip().lower()
        if not key or key in seen:
            continue
        seen.add(key)
        result.append(item.strip())
    return result
