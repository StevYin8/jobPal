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
    return ""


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
