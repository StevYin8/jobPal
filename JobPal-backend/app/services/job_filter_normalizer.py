"""Normalize noisy job filter values into stable display buckets."""
from __future__ import annotations

import re
from typing import Optional


COMPANY_ALIASES = {
    "阿里巴巴": [
        "阿里", "阿里巴巴", "阿里巴巴控股集团", "阿里巴巴集团",
        "阿里巴巴集团客户商业集团", "阿里国际数字商业集团", "淘天集团",
        "淘宝集团", "天猫", "饿了么", "高德地图", "菜鸟集团", "菜鸟",
        "阿里云", "aliyun", "阿里健康", "钉钉", "dingtalk", "盒马",
    ],
    "腾讯": ["腾讯", "tencent", "腾讯游戏", "腾讯科技"],
    "字节跳动": ["字节", "字节跳动", "bytedance", "抖音", "火山引擎"],
    "美团": ["美团", "美团集团"],
    "小红书": ["小红书", "rednote"],
    "哔哩哔哩": ["哔哩哔哩", "bilibili", "b站"],
    "快手": ["快手", "kuaishou", "可灵"],
    "百度": ["百度", "baidu"],
    "网易": ["网易", "netease", "网易互娱"],
    "米哈游": ["米哈游", "mihoyo"],
    "拼多多": ["拼多多", "pdd"],
    "滴滴": ["滴滴", "滴滴出行"],
    "钉钉": ["钉钉", "dingtalk"],
    "蚂蚁集团": ["蚂蚁", "蚂蚁集团", "蚂蚁金服"],
    "虎鲸文娱集团": ["虎鲸文娱", "虎鲸文娱集团"],
}


def _compact(value: str) -> str:
    value = value.strip().lower()
    value = value.replace("（", "(").replace("）", ")")
    value = re.sub(r"\s+", "", value)
    return value


def normalize_education(value: Optional[str]) -> Optional[str]:
    if not value:
        return None
    text = _compact(str(value))
    if not text or text in {"unknown", "未知", "其他", "other", "-", "无"}:
        return None
    if any(token in text for token in ["不限", "无学历要求", "学历不限", "不要求"]):
        return "学历不限"
    if any(token in text for token in ["博士", "phd", "doctor"]):
        return "博士"
    if any(token in text for token in ["硕士", "研究生", "master"]):
        return "硕士"
    if any(token in text for token in ["本科", "学士", "bachelor"]):
        return "本科"
    if any(token in text for token in ["大专", "专科", "associate", "college"]):
        return "大专"
    if any(token in text for token in ["中专", "中技", "高中"]):
        return "高中/中专"
    if "初中" in text:
        return "初中"
    return str(value).strip()


def normalize_experience(value: Optional[str]) -> Optional[str]:
    if not value:
        return None
    raw = str(value).strip()
    text = _compact(raw)
    if not text or text in {"unknown", "未知", "其他", "other", "-", "无"}:
        return None
    if any(token in text for token in ["不限", "经验不限", "无经验要求", "应届", "校招", "校园", "实习", "在校生", "社招"]):
        if any(token in text for token in ["应届", "校招", "校园", "在校生"]):
            return "应届生"
        if "实习" in text:
            return "实习"
        return "经验不限"

    normalized = text.replace("年以上", "年").replace("年以上工作经验", "年")
    normalized = normalized.replace("工作经验", "").replace("经验", "")
    normalized = normalized.replace("+years", "年").replace("years", "年").replace("year", "年")
    normalized = normalized.replace("三", "3").replace("两", "2").replace("一", "1").replace("五", "5")

    plus_match = re.search(r"(\d+)\+?", normalized)
    range_match = re.search(r"(\d+)\s*[-~至到]\s*(\d+)", normalized)
    if range_match:
        low = int(range_match.group(1))
        high = int(range_match.group(2))
        if high <= 1:
            return "0-1年"
        if low <= 1 and high <= 3:
            return "1-3年"
        if low <= 3 and high <= 5:
            return "3-5年"
        if low <= 5 and high <= 10:
            return "5-10年"
        return "10年以上"
    if plus_match:
        years = int(plus_match.group(1))
        if years <= 0:
            return "0-1年"
        if years == 1:
            return "1-3年"
        if years <= 3:
            return "3-5年"
        if years <= 5:
            return "5-10年"
        if years <= 10:
            return "10年以上"
        return "10年以上"
    return raw


def normalize_company(value: Optional[str]) -> Optional[str]:
    if not value:
        return None
    raw = str(value).strip()
    text = _compact(raw)
    if not text or text in {"公司不限", "不限", "未知", "未知公司", "unknown", "other", "其他", "-"}:
        return None

    for canonical, aliases in COMPANY_ALIASES.items():
        alias_keys = {_compact(canonical), *[_compact(alias) for alias in aliases]}
        if text in alias_keys:
            return canonical

    for canonical, aliases in COMPANY_ALIASES.items():
        for alias in aliases:
            alias_key = _compact(alias)
            if alias_key and (text == alias_key or alias_key in text):
                return canonical

    cleaned = re.sub(r"(有限责任公司|股份有限公司|有限公司|集团有限公司|集团)$", "", raw).strip()
    return cleaned or raw


def normalize_filter_value(kind: str, value: Optional[str]) -> Optional[str]:
    if kind == "education":
        return normalize_education(value)
    if kind == "experience":
        return normalize_experience(value)
    if kind == "company":
        return normalize_company(value)
    return value.strip() if value else None
