"""Company category inference for public company search."""
from __future__ import annotations

import re
from typing import Iterable, Optional


COMPANY_CATEGORY_OPTIONS = [
    {"key": "all", "label": "全部公司"},
    {"key": "state_owned", "label": "央国企"},
    {"key": "internet", "label": "互联网"},
    {"key": "ai", "label": "AI"},
    {"key": "auto", "label": "汽车行业"},
    {"key": "real_estate", "label": "房地产"},
    {"key": "foreign", "label": "外企"},
    {"key": "bank", "label": "银行"},
    {"key": "finance", "label": "金融"},
    {"key": "game_media", "label": "游戏文娱"},
    {"key": "hardware", "label": "硬件制造"},
    {"key": "consumer", "label": "消费零售"},
    {"key": "education", "label": "教育"},
    {"key": "other", "label": "其他"},
]

_CATEGORY_LABELS = {item["key"]: item["label"] for item in COMPANY_CATEGORY_OPTIONS}
_CATEGORY_KEYS = set(_CATEGORY_LABELS)

_REAL_ESTATE_IDS = {
    "beike",
    "vanke",
    "longfor",
    "country_garden",
    "cscec",
    "cccc",
    "glodon",
}
_REAL_ESTATE_KEYWORDS = ("房地产", "地产", "物业", "建筑", "建工", "城建", "住建", "贝壳", "万科", "龙湖", "碧桂园", "中建")
_AUTO_KEYWORDS = ("汽车", "新能源车", "电动车", "自动驾驶", "车联网", "整车", "主机厂", "出行", "智能驾驶")
_AI_KEYWORDS = ("人工智能", "大模型", "芯片", "半导体", "算力", "机器人", "智能体", "自动驾驶")
_BANK_KEYWORDS = ("银行", "商业银行", "政策性银行", "农商行", "城商行", "信用社")
_FINANCE_KEYWORDS = ("银行", "金融", "证券", "保险", "基金", "资管", "信托", "融资租赁")
_CONSUMER_KEYWORDS = ("消费", "零售", "电商", "餐饮", "食品", "美妆", "服饰", "物流", "快递")
_EDUCATION_KEYWORDS = ("教育", "培训", "学校", "教培")
_GAME_MEDIA_KEYWORDS = ("游戏", "文娱", "视频", "音乐", "直播", "影视", "动漫", "内容社区")


def normalize_company_category(value: Optional[str]) -> str:
    """Return a supported category key, defaulting to other."""
    key = str(value or "").strip()
    return key if key in _CATEGORY_KEYS and key != "all" else "other"


def company_category_label(category: Optional[str]) -> str:
    return _CATEGORY_LABELS.get(normalize_company_category(category), _CATEGORY_LABELS["other"])


def company_category_options(used_categories: Iterable[str] = ()) -> list[dict[str, str]]:
    used = {normalize_company_category(category) for category in used_categories}
    return [
        item
        for item in COMPANY_CATEGORY_OPTIONS
        if item["key"] == "all" or item["key"] in used
    ]


def infer_company_category(
    *,
    company_id: str = "",
    company_name: str = "",
    industry: str = "",
    config_group: str = "",
) -> str:
    """Infer a durable product-facing company category key."""
    normalized_id = str(company_id or "").strip().lower()
    group = str(config_group or "").strip()
    text = " ".join(
        item
        for item in [normalized_id, company_name or "", industry or ""]
        if item
    ).lower()

    if normalized_id in _REAL_ESTATE_IDS or any(keyword.lower() in text for keyword in _REAL_ESTATE_KEYWORDS):
        return "real_estate"
    if group == "state_bank" or any(keyword.lower() in text for keyword in _BANK_KEYWORDS):
        return "bank"
    if group == "central_soe":
        return "state_owned"
    if group in {"tech_giant", "second_tier_tech"}:
        return "internet"
    if group == "game":
        return "game_media"
    if group == "ai_chip" or any(keyword.lower() in text for keyword in _AI_KEYWORDS) or re.search(r"(^|[_\s-])ai([_\s-]|$)", text):
        return "ai"
    if group == "ev_auto" or any(keyword.lower() in text for keyword in _AUTO_KEYWORDS):
        return "auto"
    if group == "foreign":
        return "foreign"
    if group == "hardware":
        return "hardware"
    if any(keyword.lower() in text for keyword in _FINANCE_KEYWORDS):
        return "finance"
    if any(keyword.lower() in text for keyword in _GAME_MEDIA_KEYWORDS):
        return "game_media"
    if any(keyword.lower() in text for keyword in _CONSUMER_KEYWORDS):
        return "consumer"
    if any(keyword.lower() in text for keyword in _EDUCATION_KEYWORDS):
        return "education"
    return "other"
