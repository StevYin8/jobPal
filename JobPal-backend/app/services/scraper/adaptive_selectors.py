"""Adaptive HTML extraction helpers for company career pages.

These helpers borrow the useful parts of Scrapling's approach for this codebase:
selectors should be resilient to small DOM/class changes, but they must stay a
fallback so configured crawlers keep their deterministic behavior.
"""
from __future__ import annotations

import re
from dataclasses import dataclass
from typing import Any, Iterable, List, Optional

from bs4 import BeautifulSoup
from bs4.element import Tag


_JOB_ATTR_RE = re.compile(
    r"(job|position|career|recruit|vacancy|opening|posting|post|role|职位|岗位|招聘)",
    re.IGNORECASE,
)
_NOISE_RE = re.compile(
    r"(nav|menu|footer|header|banner|filter|pagination|crumb|login|modal|广告|导航|筛选|分页)",
    re.IGNORECASE,
)
_PAGE_CHROME_TEXT_RE = re.compile(
    r"(首页|企业名录|招聘动态|为什么选择|员工福利|服务与支持|解决方案|了解详情|"
    r"产品中心|新闻中心|热门产品|开发者社区|企业文化|联系我们|隐私政策|"
    r"版权所有|ICP备案|公众号|扫码|关注我们|公司介绍|关于我们)",
    re.IGNORECASE,
)
_CITY_RE = re.compile(
    r"((?:[\u4e00-\u9fa5]+[·/])?[\u4e00-\u9fa5]{2,}(?:市|区|县|新区|开发区|高新区|自治州|自治县))"
    r"|(北京|上海|天津|重庆|深圳|广州|杭州|成都|南京|苏州|武汉|西安|长沙|厦门|郑州|青岛|合肥|无锡|宁波|佛山|东莞|珠海|香港|澳门|台北)"
)
_SALARY_RE = re.compile(
    r"(\d+(?:\.\d+)?\s*[-~至]\s*\d+(?:\.\d+)?\s*[kK千万wW]|"
    r"\d+(?:\.\d+)?\s*[kK千万wW]\s*[-~至]\s*\d+(?:\.\d+)?\s*[kK千瓦wW]?|"
    r"面议|薪资面议|待遇面议)"
)
_EXPERIENCE_RE = re.compile(r"(\d+\s*[-~至]\s*\d+\s*年|\d+\s*年以上|经验不限|不限经验|应届|实习)")
_EDUCATION_RE = re.compile(r"(博士|硕士|本科|大专|高中|学历不限|不限学历)")


@dataclass(frozen=True)
class AdaptiveMatch:
    element: Tag
    score: int
    reason: str


def find_job_like_cards(container: BeautifulSoup | Tag, limit: int = 120) -> List[Tag]:
    """Find likely job cards when configured CSS selectors no longer match."""
    candidates: List[AdaptiveMatch] = []
    for element in _iter_candidate_elements(container):
        score, reason = _score_job_card(element)
        if score >= 5:
            candidates.append(AdaptiveMatch(element=element, score=score, reason=reason))

    candidates.sort(key=lambda item: item.score, reverse=True)
    selected: List[Tag] = []
    for match in candidates:
        if _is_nested_duplicate(match.element, selected):
            continue
        selected.append(match.element)
        if len(selected) >= limit:
            break
    return selected


def extract_adaptive_field(element: Tag, field_name: str) -> Optional[str]:
    """Extract a common job field from a likely card using semantic hints."""
    if field_name == "url":
        return _extract_url(element)
    if field_name == "title":
        return _extract_title(element)

    text = _compact_text(element)
    if not text:
        return None

    if field_name == "city":
        match = _CITY_RE.search(text)
    elif field_name == "salary":
        match = _SALARY_RE.search(text)
    elif field_name == "experience":
        match = _EXPERIENCE_RE.search(text)
    elif field_name == "education":
        match = _EDUCATION_RE.search(text)
    else:
        match = None

    if not match:
        return None
    return next((group for group in match.groups() if group), match.group(0)).strip()


def _iter_candidate_elements(container: BeautifulSoup | Tag) -> Iterable[Tag]:
    for element in container.find_all(("a", "article", "li", "tr", "section", "div")):
        if not isinstance(element, Tag):
            continue
        text = _compact_text(element)
        if not 6 <= len(text) <= 900:
            continue
        if _PAGE_CHROME_TEXT_RE.search(text) and not _has_job_semantics(text):
            continue
        yield element


def _score_job_card(element: Tag) -> tuple[int, str]:
    attrs = _attr_blob(element)
    text = _compact_text(element)
    score = 0
    reasons: list[str] = []

    if _NOISE_RE.search(attrs):
        score -= 4
        reasons.append("noise_attr")
    if _PAGE_CHROME_TEXT_RE.search(text):
        score -= 5
        reasons.append("page_chrome")
    if _JOB_ATTR_RE.search(attrs):
        score += 3
        reasons.append("job_attr")
    if element.name in {"a", "li", "tr", "article"}:
        score += 1
        reasons.append(element.name)
    if element.find("a", href=True) or element.get("href"):
        score += 1
        reasons.append("href")
    if _CITY_RE.search(text):
        score += 2
        reasons.append("city")
    if _EXPERIENCE_RE.search(text):
        score += 1
        reasons.append("experience")
    if _EDUCATION_RE.search(text):
        score += 1
        reasons.append("education")
    if _SALARY_RE.search(text):
        score += 1
        reasons.append("salary")
    if _looks_like_title(_first_meaningful_line(element)):
        score += 2
        reasons.append("title")
    if not _has_job_semantics(text):
        score -= 3
        reasons.append("weak_job_semantics")
    if len(text) > 650:
        score -= 2
        reasons.append("too_large")

    return score, ",".join(reasons)


def _extract_url(element: Tag) -> Optional[str]:
    for attr in ("href", "data-href", "data-url", "data-link", "data-target"):
        value = element.get(attr)
        if isinstance(value, str) and value.strip():
            return value.strip()
    link = element.find("a", href=True)
    if link:
        href = link.get("href")
        if isinstance(href, str) and href.strip():
            return href.strip()
    return None


def _extract_title(element: Tag) -> Optional[str]:
    title_selectors = (
        "[class*=title i]",
        "[class*=name i]",
        "[class*=position i]",
        "[class*=job i]",
        "[data-title]",
        "h1",
        "h2",
        "h3",
        "a",
    )
    for selector in title_selectors:
        found = element.select_one(selector)
        if not found:
            continue
        if found.has_attr("data-title"):
            value = str(found.get("data-title") or "").strip()
        else:
            value = found.get_text(" ", strip=True)
        if _looks_like_title(value):
            return value

    line = _first_meaningful_line(element)
    return line if _looks_like_title(line) else None


def _looks_like_title(value: Optional[str]) -> bool:
    if not value:
        return False
    value = re.sub(r"\s+", " ", value).strip()
    if not 3 <= len(value) <= 80:
        return False
    if _NOISE_RE.search(value):
        return False
    if value in {
        "首页", "社会招聘", "校园招聘", "全部职位", "查看更多", "登录", "注册",
        "企业名录", "服务与支持", "解决方案", "产品中心", "新闻中心", "热门产品",
        "开发者社区", "企业文化", "关于我们", "联系我们",
    }:
        return False
    if _PAGE_CHROME_TEXT_RE.search(value) and not _has_job_semantics(value):
        return False
    return True


def _has_job_semantics(value: str) -> bool:
    return bool(
        _EXPERIENCE_RE.search(value)
        or _EDUCATION_RE.search(value)
        or _SALARY_RE.search(value)
        or re.search(
            r"(工程师|经理|专家|专员|主管|负责人|研究员|开发|运营|销售|产品|"
            r"算法|设计|测试|架构|顾问|实习|校招|社招|岗位职责|任职要求|职位描述)",
            value,
        )
    )


def _first_meaningful_line(element: Tag) -> Optional[str]:
    text = element.get_text("\n", strip=True)
    for line in (part.strip() for part in text.splitlines()):
        if _looks_like_title(line):
            return line
    return None


def _compact_text(element: Any) -> str:
    if hasattr(element, "get_text"):
        return re.sub(r"\s+", " ", element.get_text(" ", strip=True)).strip()
    return re.sub(r"\s+", " ", str(element)).strip()


def _attr_blob(element: Tag) -> str:
    pieces: list[str] = [element.name or ""]
    for key, value in element.attrs.items():
        if isinstance(value, list):
            value = " ".join(str(item) for item in value)
        pieces.append(f"{key}={value}")
    return " ".join(pieces)


def _is_nested_duplicate(element: Tag, selected: list[Tag]) -> bool:
    for existing in selected:
        if element is existing:
            return True
        if _same_text(element, existing):
            return True
        if element in existing.find_all(True) and len(_compact_text(element)) <= len(_compact_text(existing)):
            return True
        if existing in element.find_all(True) and len(_compact_text(existing)) <= len(_compact_text(element)):
            return True
    return False


def _same_text(left: Tag, right: Tag) -> bool:
    left_text = _compact_text(left)
    right_text = _compact_text(right)
    return bool(left_text and right_text and left_text == right_text)
