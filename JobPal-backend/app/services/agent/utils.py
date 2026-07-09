"""Shared helpers for jojo agent services."""
import base64
import hashlib
import json
import math
import re
from typing import Any, Dict, List, Optional


def safe_json_loads(value: Optional[str], default: Any) -> Any:
    if not value:
        return default
    try:
        return json.loads(value)
    except (TypeError, json.JSONDecodeError):
        return default


def truncate(value: Any, limit: int = 1200) -> str:
    text = "" if value is None else str(value)
    text = re.sub(r"\s+", " ", text).strip()
    if len(text) <= limit:
        return text
    return text[:limit] + f"... [truncated, len={len(text)}]"


def listify(value: Any) -> List[str]:
    if value is None:
        return []
    if isinstance(value, str):
        return [value] if value.strip() else []
    if isinstance(value, (list, tuple, set)):
        return [str(item) for item in value if item]
    return [str(value)]


def normalize_job_id_list(value: Any, limit: int = 50) -> List[str]:
    """Normalize job id values from agent options or payloads."""
    if value is None:
        return []
    raw_items = value if isinstance(value, (list, tuple, set)) else [value]
    seen = set()
    result: List[str] = []
    for item in raw_items:
        text = str(item or "").strip()
        if not text or text in seen:
            continue
        seen.add(text)
        result.append(text)
        if len(result) >= limit:
            break
    return result


def normalize_job_signature(company: Any = "", title: Any = "") -> str:
    """Build a stable comparison key for a job when the numeric id is unavailable."""
    company_text = re.sub(r"\s+", "", str(company or "").strip().lower())
    title_text = re.sub(r"\s+", "", str(title or "").strip().lower())
    if not company_text or not title_text:
        return ""
    return f"{company_text}::{title_text}"


def normalize_job_signature_list(value: Any, limit: int = 50) -> List[str]:
    """Normalize company/title pairs supplied by the web client or parsed from history."""
    if value is None:
        return []
    raw_items = value if isinstance(value, (list, tuple, set)) else [value]
    seen = set()
    result: List[str] = []
    for item in raw_items:
        signature = ""
        if isinstance(item, dict):
            signature = (
                item.get("signature")
                or normalize_job_signature(item.get("company"), item.get("title") or item.get("job_title"))
            )
        else:
            signature = str(item or "").strip()
        signature = re.sub(r"\s+", "", str(signature or "").strip().lower())
        if not signature or "::" not in signature or signature in seen:
            continue
        seen.add(signature)
        result.append(signature)
        if len(result) >= limit:
            break
    return result


def is_more_job_recommendation_request(text: Any) -> bool:
    """Return true when the user is asking for another batch of job recommendations."""
    value = str(text or "").lower()
    if not re.search(r"(推荐|岗位|职位|机会|agent|大模型|ai)", value, re.I):
        return False
    return bool(re.search(r"(再|继续|还有|更多|换一批|下一批|另一批|另外|其他|别的|新的)", value))


def extract_job_signatures_from_text(text: Any, limit: int = 50) -> List[str]:
    """Best-effort extraction of previously shown job company/title pairs from chat history."""
    value = str(text or "")
    if not value.strip():
        return []
    seen = set()
    result: List[str] = []
    patterns = [
        r"(?:首推[:：]\s*)?([A-Za-z0-9\u4e00-\u9fa5][A-Za-z0-9\u4e00-\u9fa5&（）()·.\s]{1,60}?)\s*[-－]\s*([^\n。；;，,]{2,100})",
        r"(?:公司|企业)[:：]\s*([^\n，,；;。]{2,60}).{0,24}?(?:岗位|职位)[:：]\s*([^\n，,；;。]{2,100})",
    ]
    for pattern in patterns:
        for match in re.finditer(pattern, value):
            company = re.sub(r"^\s*\d+[.、)]?\s*", "", match.group(1) or "").strip()
            title = re.split(r"\s*[·|]\s*|查看详情|推荐理由|风险点|下一步动作", match.group(2) or "")[0].strip()
            signature = normalize_job_signature(company, title)
            if not signature or signature in seen:
                continue
            seen.add(signature)
            result.append(signature)
            if len(result) >= limit:
                return result
    return result


def requested_excluded_job_ids(request_or_options: Any, limit: int = 50) -> List[str]:
    """Extract job ids that should not be recommended again in this turn."""
    options = getattr(request_or_options, "agent_options", request_or_options) or {}
    if not isinstance(options, dict):
        return []
    ids: List[str] = []
    for key in ("exclude_job_ids", "excluded_job_ids", "previous_recommended_job_ids", "seen_job_ids"):
        ids.extend(normalize_job_id_list(options.get(key), limit=limit))
        if len(ids) >= limit:
            break
    return normalize_job_id_list(ids, limit=limit)


def requested_excluded_job_signatures(request_or_options: Any, limit: int = 50) -> List[str]:
    """Extract company/title signatures that should not be recommended again."""
    options = getattr(request_or_options, "agent_options", request_or_options) or {}
    signatures: List[str] = []
    if isinstance(options, dict):
        for key in (
            "exclude_job_signatures",
            "excluded_job_signatures",
            "previous_recommended_job_signatures",
            "seen_job_signatures",
            "previous_recommended_jobs",
            "seen_jobs",
        ):
            signatures.extend(normalize_job_signature_list(options.get(key), limit=limit))
            if len(signatures) >= limit:
                break

    request_message = getattr(request_or_options, "message", "")
    history = getattr(request_or_options, "history", None) or []
    if is_more_job_recommendation_request(request_message):
        for item in history:
            role = getattr(item, "role", None)
            content = getattr(item, "content", None)
            if role != "assistant" or not content:
                continue
            signatures.extend(extract_job_signatures_from_text(content, limit=limit))
            if len(signatures) >= limit:
                break
    return normalize_job_signature_list(signatures, limit=limit)


def extract_keywords(text: str, limit: int = 8) -> List[str]:
    text = (text or "").lower()
    tokens = re.findall(r"[a-zA-Z][a-zA-Z0-9+#.-]{1,}|[\u4e00-\u9fa5]{2,}", text)
    stop = {
        "帮我", "这个", "岗位", "职位", "简历", "分析", "准备", "面试", "一下", "是否",
        "适合", "怎么", "哪些", "什么", "jobpal", "jojo", "offer",
    }
    seen = set()
    result = []
    for token in tokens:
        if token in stop or token.isdigit():
            continue
        if token not in seen:
            seen.add(token)
            result.append(token)
        if len(result) >= limit:
            break
    return result


CHINESE_COUNT_VALUES = {
    "一": 1,
    "两": 2,
    "二": 2,
    "三": 3,
    "四": 4,
    "五": 5,
    "六": 6,
    "七": 7,
    "八": 8,
    "九": 9,
    "十": 10,
}


def _parse_count_token(value: Any) -> Optional[int]:
    if value is None:
        return None
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        number = int(value)
        return number if number > 0 else None
    text = str(value or "").strip()
    if not text:
        return None
    if text.isdigit():
        number = int(text)
        return number if number > 0 else None
    if text in CHINESE_COUNT_VALUES:
        return CHINESE_COUNT_VALUES[text]
    if len(text) == 2 and text.startswith("十") and text[1] in CHINESE_COUNT_VALUES:
        return 10 + CHINESE_COUNT_VALUES[text[1]]
    if len(text) == 2 and text.endswith("十") and text[0] in CHINESE_COUNT_VALUES:
        return CHINESE_COUNT_VALUES[text[0]] * 10
    if len(text) == 3 and text[1] == "十" and text[0] in CHINESE_COUNT_VALUES and text[2] in CHINESE_COUNT_VALUES:
        return CHINESE_COUNT_VALUES[text[0]] * 10 + CHINESE_COUNT_VALUES[text[2]]
    return None


def requested_recommendation_count(request_or_text: Any, default: int = 3, max_count: int = 5) -> int:
    """Extract how many job recommendations the user asked for.

    Ambiguous wording like "推荐几个岗位" keeps the product default. Explicit
    wording like "推荐一个" or agent_options values becomes a hard count.
    """
    options = getattr(request_or_text, "agent_options", None) or {}
    for key in ("recommendation_count", "job_recommendation_count", "job_count", "limit", "count"):
        count = _parse_count_token(options.get(key))
        if count:
            return max(1, min(count, max_count))

    text = getattr(request_or_text, "message", request_or_text)
    text = str(text or "")
    if not text:
        return default

    if re.search(r"(只|仅|就|最|唯一|一个最|1\s*个最).{0,8}(推荐|岗位|职位|机会)", text):
        return 1

    patterns = [
        r"(?:推荐|找|搜索|筛选|返回|给我|展示|显示|挑|选|投递|看看|看下).{0,12}?([一二两三四五六七八九十]|\d{1,2})\s*(?:个|条|份|家).{0,40}?(?:岗位|职位|机会|公司)",
        r"([一二两三四五六七八九十]|\d{1,2})\s*(?:个|条|份|家).{0,40}?(?:岗位|职位|机会|公司)",
        r"(?:岗位|职位|机会|公司).{0,12}?([一二两三四五六七八九十]|\d{1,2})\s*(?:个|条|份|家)",
    ]
    for pattern in patterns:
        match = re.search(pattern, text)
        if not match:
            continue
        count = _parse_count_token(match.group(1))
        if count:
            return max(1, min(count, max_count))

    return max(1, min(default, max_count))


def decode_maybe_text_base64(value: Optional[str]) -> str:
    if not value:
        return ""
    try:
        decoded = base64.b64decode(value, validate=True)
        text = decoded.decode("utf-8", errors="ignore")
        if sum(1 for ch in text[:500] if ch.isprintable() or ch.isspace()) >= max(20, len(text[:500]) * 0.75):
            return text.strip()
    except Exception:
        return ""
    return ""


def extract_resume_text_from_blob(blob: Any) -> str:
    if not isinstance(blob, dict):
        return ""
    candidates = []
    for key in ("content", "text", "resume_text", "raw_markdown", "plain_text", "extracted_text"):
        value = blob.get(key)
        if isinstance(value, str) and value.strip():
            candidates.append(value.strip())
    decoded = decode_maybe_text_base64(blob.get("file_content_base64"))
    if decoded:
        candidates.append(decoded)
    return max(candidates, key=len, default="")


def _profile_scalar(value: Any) -> str:
    if value is None:
        return ""
    if isinstance(value, str):
        return value.strip()
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, dict):
        return " ".join(_profile_scalar(item) for item in value.values() if item)
    if isinstance(value, (list, tuple, set)):
        return "；".join(_profile_scalar(item) for item in value if item)
    return str(value).strip()


def extract_profile_text(profile: Any) -> str:
    """Render a structured career profile into resume-like text for Jojo."""
    if not isinstance(profile, dict):
        return ""
    lines: List[str] = []
    for label, key in [
        ("职业定位", "headline"),
        ("个人简介", "bio"),
        ("所在地", "location"),
        ("工作年限", "years_of_experience"),
    ]:
        value = _profile_scalar(profile.get(key))
        if value:
            lines.append(f"{label}：{value}")

    skills = profile.get("skills") or []
    skill_names = []
    if isinstance(skills, list):
        for item in skills:
            if isinstance(item, dict):
                name = item.get("name") or item.get("label") or item.get("title")
            else:
                name = item
            if name:
                skill_names.append(str(name))
    if skill_names:
        lines.append("技能：" + "、".join(skill_names[:40]))

    for section_label, key, fields in [
        ("工作经历", "experiences", ["company", "position", "start_date", "end_date", "description", "achievements"]),
        ("项目经历", "projects", ["name", "role", "description", "highlights", "tech_stack", "link"]),
        ("教育经历", "educations", ["school", "major", "degree", "start_date", "end_date", "description"]),
    ]:
        items = profile.get(key) or []
        if not isinstance(items, list) or not items:
            continue
        lines.append(section_label + "：")
        for item in items[:8]:
            if not isinstance(item, dict):
                text = _profile_scalar(item)
                if text:
                    lines.append(f"- {text}")
                continue
            parts = []
            for field in fields:
                value = _profile_scalar(item.get(field))
                if value:
                    parts.append(value)
            if parts:
                lines.append("- " + " | ".join(parts))
    return "\n".join(lines).strip()


def extract_profile_text_from_context(context: Dict[str, Any]) -> str:
    profiles = []
    account_profile = context.get("account_profile")
    if isinstance(account_profile, dict):
        profiles.append(account_profile)
    context_summary = context.get("context_summary") or {}
    summary_profile = context_summary.get("profile") if isinstance(context_summary, dict) else None
    if isinstance(summary_profile, dict):
        profiles.append(summary_profile)
    profile_context = context.get("profile_context")
    if isinstance(profile_context, dict):
        profiles.append(profile_context)

    chunks = []
    seen = set()
    for profile in profiles:
        text = extract_profile_text(profile)
        if text and text not in seen:
            seen.add(text)
            chunks.append(text)
    return "\n\n".join(chunks).strip()


def extract_primary_resume_text(context: Dict[str, Any]) -> str:
    context_summary = context.get("context_summary") or {}
    default_resume = context_summary.get("defaultResume") or context_summary.get("default_resume") or {}
    text = extract_resume_text_from_blob(default_resume)
    if text:
        return text

    resume_library = context.get("resume_library") or {}
    resumes = resume_library.get("resumes") if isinstance(resume_library, dict) else []
    if isinstance(resumes, list):
        sorted_resumes = sorted(
            [item for item in resumes if isinstance(item, dict)],
            key=lambda item: (not bool(item.get("is_default")), -(len(extract_resume_text_from_blob(item)) or 0)),
        )
        for item in sorted_resumes:
            text = extract_resume_text_from_blob(item)
            if text:
                return text
    context_resumes = context.get("resumes") or []
    if isinstance(context_resumes, list):
        sorted_resumes = sorted(
            [item for item in context_resumes if isinstance(item, dict)],
            key=lambda item: (not bool(item.get("is_default")), -(len(extract_resume_text_from_blob(item)) or 0)),
        )
        for item in sorted_resumes:
            text = extract_resume_text_from_blob(item)
            if text:
                return text
    return extract_profile_text_from_context(context)


def extract_selected_job(context: Dict[str, Any]) -> Dict[str, Any]:
    selected = (context.get("context_summary") or {}).get("selected_job") or {}
    if selected:
        return selected
    saved_jobs = context.get("saved_jobs") or []
    return saved_jobs[0] if saved_jobs else {}


def job_to_jd_text(job: Dict[str, Any]) -> str:
    if not job:
        return ""
    parts = [
        job.get("description"),
        job.get("job_requirements"),
        job.get("job_responsibilities"),
        " ".join(listify(job.get("tags"))),
        " ".join(listify(job.get("skills"))),
    ]
    return "\n".join(str(part) for part in parts if part).strip()


def hash_embedding(text: str, dims: int = 96) -> List[float]:
    vector = [0.0] * dims
    for token in extract_keywords(text, limit=80):
        digest = hashlib.md5(token.encode("utf-8")).hexdigest()
        index = int(digest[:8], 16) % dims
        vector[index] += 1.0
    norm = math.sqrt(sum(value * value for value in vector)) or 1.0
    return [value / norm for value in vector]


def cosine(a: List[float], b: List[float]) -> float:
    return sum(x * y for x, y in zip(a, b))
