#!/usr/bin/env python3
"""Run one local whitelist-candidate pass for company career scrapers."""

import argparse
import asyncio
import json
import os
import re
import sys
import time
from datetime import datetime
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

os.environ.setdefault("COMPANY_SCRAPER_BATCH", "1")

from app.services.scraper.sources.company_configs import (  # noqa: E402
    COMPANY_CONFIGS,
    COMPANY_P0_IDS,
    COMPANY_P1_IDS,
    COMPANY_SKIPPED_IDS,
)
from app.services.scraper.sources.company_candidate_urls import get_company_career_candidates  # noqa: E402

COMPANY_VALIDATION_DIR = ROOT / ".local" / "company_validation"
JD_MIN_LENGTH = 20
COMPANY_CANDIDATE_META = {
    candidate["id"]: candidate
    for candidate in get_company_career_candidates()
}
INVALID_TITLE_EXACT = {
    "职位",
    "职位搜索",
    "搜索职位",
    "所有职位",
    "工作机会",
    "走进中兴",
    "招聘类别",
    "职位列表",
    "招贤纳士",
    "简历投递",
    "Job Search",
    "Search Jobs",
    "Jobs",
    "Job Id",
    "Posted Date",
    "Location",
    "Category",
    "404",
    "Not Found",
    "net::ERR_CERT_DATE_INVALID",
    "net::ERR_NAME_NOT_RESOLVED",
    "企业名录",
    "招聘动态",
    "为什么选择中兴",
    "员工福利",
    "数字经济筑路者",
    "社会公众登录",
    "内部员工登录",
    "Loaded",
    "服务与支持",
    "解决方案",
    "了解详情",
    "产品中心",
    "新闻中心",
    "热门产品",
    "开发者社区",
    "企业文化",
    "查看详情",
    "关于我们",
    "联系我们",
    "请选择",
    "SEARCH CAREERS",
    "Search Careers",
    "See All Open Roles",
    "Saved jobs",
    "Clear all",
    "Options",
    "Menu",
    "菜单",
    "Search Results",
    "Job Alerts",
    "职位搜索",
    "Saved Jobs",
    "View All of Our Available Opportunities",
    "Design Engineering",
    "招贤纳士",
}
INVALID_TITLE_PATTERNS = (
    r"招聘官网$",
    r"社招$",
    r"校招$",
    r"校招.*招聘$",
    r"校园招聘$",
    r"共\d+个职位$",
    r"企业名录$",
    r"^\d{4}-\d{2}$",
    r"(菜单|电话|邮箱|地址|在线客服|了解更多|职位搜索|搜索职位)\s*[:：]?$",
    r"[\w.+-]+@[\w.-]+\.\w+|(?:\+?\d[\d -]{7,})",
    r"(上市公司|举报中心|市场监督管理局|产品超市|价值护城河|查看详情)$",
)
TITLE_JOB_KEYWORDS = (
    "工程师", "经理", "专家", "专员", "主管", "负责人", "研究员", "开发", "运营", "销售",
    "产品", "算法", "设计", "测试", "架构", "顾问", "实习",
    "投资", "管理岗", "综合岗", "服务岗", "维护岗", "企划岗", "建模岗", "业务",
    "条线", "招聘", "分公司", "支公司",
    "Engineer", "Manager", "Developer", "Intern", "Analyst", "Architect", "Scientist",
    "Designer", "Consultant", "Specialist", "Expert", "Lead", "Director", "Researcher", "Product",
    "Software", "Hardware", "Sales", "Marketing", "Operations", "Customer", "Executive", "Program",
    "Project", "Associate", "Assurance", "Consulting", "Consultant", "Tax", "Audit",
    "Cybersecurity", "Risk", "Transformation", "Finance", "Advisory", "Markets", "President", "Machine Learning", "AI",
    "Counsel", "Officer", "Compliance", "Legal", "Relations", "Cloud", "Payroll", "Reliability",
    "Representative", "Development", "Success", "Talent", "Recruiter",
    "Apprentice", "Apprentices", "Support", "Collector", "Evaluator", "Advisor", "Coordinator", "Accountant", "Loan",
    "Mortgage", "Rating", "Task", "Banker", "Apprenticeship", "Ops", "Testing", "Operator", "Technician",
    "Handler", "Fachkraft", "Mechatroniker", "Práctica", "Practica",
)
NAV_JD_KEYWORDS = (
    "搜索职位",
    "加入人才网络",
    "常见问题",
    "个人资料",
    "登录",
    "Skip to footer",
    "所有职位",
)
JOB_JD_KEYWORDS = (
    "岗位职责", "任职要求", "职位描述", "岗位描述", "工作职责", "工作内容", "岗位要求",
    "负责",
    "Responsibilities", "Requirements", "Qualifications", "What You Will Do",
    "About the role", "Job Description",
)
INVALID_LOCATION_EXACT = {
    "请选择",
    "选择城市",
    "全部城市",
    "所有地点",
    "Location",
    "Locations",
    "Region/Location",
}
INVALID_LOCATION_PATTERNS = (
    r"^(菜单|电话|邮箱|职位|部门|类别|分类|搜索|筛选)\s*[:：]?$",
    r"^No (?:previously viewed|saved) jobs$",
)


def _has_text(value: Any) -> bool:
    if isinstance(value, list):
        return any(_has_text(item) for item in value)
    return bool(str(value or "").strip())


def _job_jd_text(job: Any) -> str:
    parts = [
        getattr(job, "description", None),
        getattr(job, "job_requirements", None),
        getattr(job, "job_responsibilities", None),
    ]
    return "\n".join(str(part).strip() for part in parts if _has_text(part))


def _job_city_value(job: Any) -> Any:
    cities = getattr(job, "cities", None)
    city = getattr(job, "city", None)
    return cities if _has_text(cities) else city


def _job_title_text(job: Any) -> str:
    return str(getattr(job, "title", None) or "").strip()


def _is_real_title(job: Any) -> bool:
    title = _job_title_text(job)
    has_job_keyword = any(keyword.lower() in title.lower() for keyword in TITLE_JOB_KEYWORDS)
    if not title or title in INVALID_TITLE_EXACT:
        return False
    if re.search(r"(公司名称|姓名|电话|邮箱|验证码|留言内容)\s*[:：]\s*\*?$", title):
        return False
    if re.match(r"^Learn more about\s+", title, flags=re.IGNORECASE):
        return False
    if re.match(r"^Job Requisition:\s*\d+\s+", title, flags=re.IGNORECASE) and has_job_keyword:
        return True
    if re.search(r"(汽车|金融|零售|政务|能源|制造|互联网).{0,30}查看详情", title):
        return False
    if any(re.search(pattern, title) for pattern in INVALID_TITLE_PATTERNS) and not has_job_keyword:
        return False
    if len(title) > 40 and not has_job_keyword:
        return False
    if len(title) > 120:
        return False
    if len(title) > 80 and not has_job_keyword:
        return False
    if title.isdigit() or title.endswith(" 职位"):
        return False
    if len(title) < 3:
        return False
    return True


def _is_real_jd_text(text: str) -> bool:
    cleaned = str(text or "").strip()
    if len(cleaned) <= JD_MIN_LENGTH:
        return False
    normalized = re.sub(r"\s+", " ", cleaned).lower()
    invalid_markers = (
        "404.that’s an error",
        "404.that's an error",
        "404 not found",
        "http error 404",
        "requested url was not found",
        "页面不存在",
        "网页不存在",
        "职位已失效",
        "该职位已失效",
        "职位不存在",
        "职位已关闭",
        "no saved jobs",
        "search results searchkeyword search",
    )
    if any(marker in normalized for marker in invalid_markers):
        return False
    nav_hits = sum(1 for kw in NAV_JD_KEYWORDS if kw in cleaned)
    # Short strings dominated by site chrome should not pass as JD.
    if nav_hits >= 3 and len(cleaned) < 500:
        return False
    return True


def _is_real_location(job: Any) -> bool:
    value = _job_city_value(job)
    text = ", ".join(str(v) for v in value) if isinstance(value, list) else str(value or "")
    text = re.sub(r"\s+", " ", text).strip()
    if not text:
        return False
    if text in INVALID_LOCATION_EXACT:
        return False
    if "请选择" in text and len(text) > 20:
        return False
    if any(re.search(pattern, text, flags=re.IGNORECASE) for pattern in INVALID_LOCATION_PATTERNS):
        return False
    return True


def _job_condition_flags(job: Any) -> dict[str, bool]:
    jd_text = _job_jd_text(job)
    return {
        "title": _is_real_title(job),
        "company": _has_text(getattr(job, "company", None)),
        "url": _is_real_job_url(getattr(job, "url", None)),
        "city": _has_text(_job_city_value(job)) and _is_real_location(job),
        "jd": _is_real_jd_text(jd_text),
    }


def _is_real_job_url(value: Any) -> bool:
    url = str(value or "").strip()
    if not url:
        return False
    lowered = url.lower()
    if lowered.startswith(("javascript:", "mailto:", "tel:")):
        return False
    if "linkedin.com" in lowered and "/jobs/view/" not in lowered:
        return False
    if any(token in lowered for token in ("facebook.com", "twitter.com", "weibo.com/share")):
        return False
    return lowered.startswith(("http://", "https://"))


def _has_jd(job: Any) -> bool:
    return _job_condition_flags(job)["jd"]


def _is_complete(job: Any) -> bool:
    return all(_job_condition_flags(job).values())


def _stats(jobs: list[Any]) -> dict[str, Any]:
    total = len(jobs)
    flags = [_job_condition_flags(job) for job in jobs]
    return {
        "observed_jobs": total,
        "title": sum(1 for item in flags if item["title"]),
        "company": sum(1 for item in flags if item["company"]),
        "url": sum(1 for item in flags if item["url"]),
        "address": sum(1 for item in flags if item["city"]),
        "jd": sum(1 for item in flags if item["jd"]),
        "fully_complete_jobs": sum(1 for item in flags if all(item.values())),
        "fully_complete_rate": round(sum(1 for item in flags if all(item.values())) / total, 4) if total else None,
    }


def _criteria_from_stats(stats: dict[str, Any]) -> list[dict[str, Any]]:
    observed = int(stats.get("observed_jobs") or 0)
    return [
        {"key": "observed_jobs", "label": "至少抓到 1 个岗位", "passed": observed > 0},
        {"key": "title", "label": "每个岗位有岗位名", "passed": stats.get("title") == observed and observed > 0},
        {"key": "company", "label": "每个岗位有公司名", "passed": stats.get("company") == observed and observed > 0},
        {"key": "url", "label": "每个岗位有真实 URL", "passed": stats.get("url") == observed and observed > 0},
        {"key": "city", "label": "每个岗位有城市/地址", "passed": stats.get("address") == observed and observed > 0},
        {"key": "jd", "label": f"每个岗位有 JD 正文且长度 > {JD_MIN_LENGTH}", "passed": stats.get("jd") == observed and observed > 0},
    ]


def _job_sample(job: Any) -> dict[str, Any]:
    city = _job_city_value(job)
    jd_text = _job_jd_text(job).strip()
    return {
        "title": getattr(job, "title", None),
        "company": getattr(job, "company", None),
        "url": getattr(job, "url", None),
        "city": ", ".join(city) if isinstance(city, list) else city,
        "department": getattr(job, "department", None),
        "jd_length": len(jd_text),
        "jd_preview": jd_text[:300],
        "conditions": _job_condition_flags(job),
    }


def _validation_cache_path(company_id: str) -> Path:
    safe_id = re.sub(r"[^a-zA-Z0-9._-]+", "_", company_id)
    return COMPANY_VALIDATION_DIR / f"{safe_id}.json"


def _persist_validation_cache(result: dict[str, Any], jobs: list[Any], newly_whitelisted: bool) -> str:
    stats = result.get("stats") or {}
    payload = {
        "company_id": result["company_id"],
        "company_name": result.get("company_name"),
        "career_url": result.get("career_url"),
        "status": result.get("status"),
        "generated_at": result.get("generated_at"),
        "elapsed_seconds": result.get("elapsed_seconds"),
        "max_pages": result.get("max_pages"),
        "timeout": result.get("timeout"),
        "criteria": _criteria_from_stats(stats),
        "stats": {
            "observed_jobs": stats.get("observed_jobs", 0),
            "title": stats.get("title", 0),
            "company": stats.get("company", 0),
            "url": stats.get("url", 0),
            "city": stats.get("address", 0),
            "jd": stats.get("jd", 0),
            "fully_complete_jobs": stats.get("fully_complete_jobs", 0),
            "fully_complete_rate": stats.get("fully_complete_rate"),
        },
        "jobs": [_job_sample(job) for job in jobs[:20]],
        "cache_path": str(_validation_cache_path(result["company_id"])),
        "from_cache": False,
        "validation_source": "whitelist_candidate_once",
        "newly_whitelisted": newly_whitelisted,
        "whitelist_verified": result.get("status") == "eligible",
    }
    if result.get("skip_reason"):
        payload["skip_reason"] = result["skip_reason"]
    if result.get("error"):
        payload["error"] = result["error"]
    COMPANY_VALIDATION_DIR.mkdir(parents=True, exist_ok=True)
    path = _validation_cache_path(result["company_id"])
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    return str(path)


async def validate_company(company_id: str, max_pages: int, timeout: int, include_skipped: bool = False) -> dict[str, Any]:
    config = COMPANY_CONFIGS[company_id]
    if not include_skipped and company_id in set(COMPANY_SKIPPED_IDS):
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": "skipped",
            "generated_at": datetime.now().isoformat(),
            "elapsed_seconds": 0,
            "skip_reason": "candidate is not a company-owned career page or has no reliable company-specific job postings",
        }
    scraper = config.create_scraper(headless=True)
    started = time.time()
    try:
        jobs = await asyncio.wait_for(
            scraper.fetch_all_jobs(max_pages=max_pages, fetch_details=False),
            timeout=timeout,
        )
        if jobs:
            original_count = len(jobs)
            scraper.config.validate_detail_url_on_list = True
            scraper.config.detail_url_validation_limit = original_count
            scraper.config.detail_url_validation_concurrency = min(
                4,
                max(1, int(getattr(config, "detail_url_validation_concurrency", 4) or 4)),
            )
            jobs = await asyncio.wait_for(
                scraper._filter_jobs_by_valid_detail_urls(jobs),
                timeout=timeout,
            )
            if original_count and not jobs:
                return {
                    "company_id": company_id,
                    "company_name": config.company_name,
                    "career_url": config.career_url,
                    "status": "ineligible",
                    "generated_at": datetime.now().isoformat(),
                    "elapsed_seconds": round(time.time() - started, 2),
                    "max_pages": max_pages,
                    "timeout": timeout,
                    "stats": _stats([]),
                    "jobs": [],
                    "skip_reason": "all observed jobs failed detail URL reachability/title-match validation",
                }
        stats = _stats(jobs)
        status = "eligible" if stats["observed_jobs"] > 0 and stats["fully_complete_jobs"] == stats["observed_jobs"] else "ineligible"
        generated_at = datetime.now().isoformat()
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": status,
            "generated_at": generated_at,
            "elapsed_seconds": round(time.time() - started, 2),
            "max_pages": max_pages,
            "timeout": timeout,
            "stats": stats,
            "jobs": jobs,
        }
    except asyncio.TimeoutError:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": "timeout",
            "generated_at": datetime.now().isoformat(),
            "elapsed_seconds": round(time.time() - started, 2),
        }
    except Exception as exc:
        return {
            "company_id": company_id,
            "company_name": config.company_name,
            "career_url": config.career_url,
            "status": "failed",
            "generated_at": datetime.now().isoformat(),
            "elapsed_seconds": round(time.time() - started, 2),
            "error": str(exc)[:300],
        }
    finally:
        await scraper.close()


async def run(companies: list[str], max_pages: int, timeout: int, include_skipped: bool = False) -> dict[str, Any]:
    results = []
    for company_id in companies:
        result = await validate_company(company_id, max_pages, timeout, include_skipped=include_skipped)
        results.append(result)
        print(
            json.dumps(
                {
                    k: v
                    for k, v in result.items()
                    if k not in {"jobs"}
                },
                ensure_ascii=False,
            ),
            flush=True,
        )
        await asyncio.sleep(1)
    return {
        "generated_at": datetime.now().isoformat(),
        "max_pages": max_pages,
        "timeout": timeout,
        "results": results,
        "eligible_company_ids": [r["company_id"] for r in results if r["status"] == "eligible"],
    }


def update_whitelist(company_ids: list[str]) -> list[str]:
    if not company_ids:
        return []

    path = ROOT / "app/services/scraper/sources/company_configs.py"
    text = path.read_text(encoding="utf-8")
    existing = set(COMPANY_P0_IDS + COMPANY_P1_IDS)
    additions = [company_id for company_id in company_ids if company_id not in existing]
    if not additions:
        return []

    insertion = "".join(
        f'    "{company_id}",      # ✅ 本轮新增（一次性候选验证：所有抓取职位满足岗位名+公司+URL+地址+JD）\n'
        for company_id in additions
    )
    text = _insert_before_tuple_end(text, "COMPANY_P1_IDS", insertion)
    for batch_name in ("companies_batch_a", "companies_batch_b", "companies_batch_c"):
        batch_ids = [company_id for company_id in additions if _batch_name_for_company(company_id) == batch_name]
        if not batch_ids:
            continue
        batch_insertion = "".join(f'        "{company_id}",\n' for company_id in batch_ids)
        text = _insert_before_tuple_end(text, f'"{batch_name}"', batch_insertion)
    text = _remove_from_skipped_tuple(text, additions)
    path.write_text(text, encoding="utf-8")
    return additions


def _remove_from_skipped_tuple(text: str, company_ids: list[str]) -> str:
    block_name = "COMPANY_SKIPPED_IDS"
    block_idx = text.find(block_name)
    if block_idx == -1:
        raise RuntimeError("failed to locate COMPANY_SKIPPED_IDS block")

    tuple_start = text.find("(", block_idx)
    if tuple_start == -1:
        raise RuntimeError("failed to locate COMPANY_SKIPPED_IDS tuple start")

    depth = 0
    tuple_end = -1
    for idx in range(tuple_start, len(text)):
        char = text[idx]
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                tuple_end = idx
                break
    if tuple_end == -1:
        raise RuntimeError("failed to locate COMPANY_SKIPPED_IDS tuple end")

    prefix = text[:tuple_start + 1]
    block = text[tuple_start + 1:tuple_end]
    suffix = text[tuple_end:]
    for company_id in company_ids:
        block = re.sub(
            rf'^[ \t]*"{re.escape(company_id)}",[^\n]*(?:\n|$)',
            "",
            block,
            flags=re.MULTILINE,
        )
    return prefix + block + suffix


def _insert_before_tuple_end(text: str, marker: str, insertion: str) -> str:
    block_idx = text.find(marker)
    if block_idx == -1:
        raise RuntimeError(f"failed to locate {marker} block")

    tuple_start = text.find("(", block_idx)
    if tuple_start == -1:
        raise RuntimeError(f"failed to locate {marker} tuple start")

    depth = 0
    tuple_end = -1
    for idx in range(tuple_start, len(text)):
        char = text[idx]
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                tuple_end = idx
                break
    if tuple_end == -1:
        raise RuntimeError(f"failed to locate {marker} tuple end")
    return text[:tuple_end] + insertion + text[tuple_end:]


def _batch_name_for_company(company_id: str) -> str:
    group = (COMPANY_CANDIDATE_META.get(company_id) or {}).get("group") or ""
    if group in {"互联网大厂", "游戏文娱"} or any(
        keyword in group
        for keyword in ("互联网", "电商", "本地生活", "全球科技")
    ):
        return "companies_batch_a"
    if any(keyword in group for keyword in ("央国企", "银行", "金融", "硬件", "制造", "汽车", "新能源", "通信", "消费零售", "产业集团")):
        return "companies_batch_c"
    return "companies_batch_b"


def update_skipped(company_ids: list[str], reason: str) -> list[str]:
    if not company_ids:
        return []

    path = ROOT / "app/services/scraper/sources/company_configs.py"
    text = path.read_text(encoding="utf-8")
    existing = set(COMPANY_SKIPPED_IDS)
    additions = [company_id for company_id in company_ids if company_id not in existing]
    if not additions:
        return []

    block_name = "COMPANY_SKIPPED_IDS"
    block_idx = text.find(block_name)
    if block_idx == -1:
        raise RuntimeError("failed to locate COMPANY_SKIPPED_IDS block")

    tuple_start = text.find("(", block_idx)
    if tuple_start == -1:
        raise RuntimeError("failed to locate COMPANY_SKIPPED_IDS tuple start")

    depth = 0
    tuple_end = -1
    for idx in range(tuple_start, len(text)):
        char = text[idx]
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                tuple_end = idx
                break
    if tuple_end == -1:
        raise RuntimeError("failed to locate COMPANY_SKIPPED_IDS tuple end")

    comment = reason.replace("\n", " ").strip()[:80] or "未找到可验证的公司职位信息"
    insertion = "".join(
        f'    "{company_id}",          # {comment}\n'
        for company_id in additions
    )
    text = text[:tuple_end] + insertion + text[tuple_end:]
    path.write_text(text, encoding="utf-8")
    return additions


def persist_validation_results(results: list[dict[str, Any]], newly_whitelisted_ids: set[str]) -> None:
    for result in results:
        jobs = result.pop("jobs", None) or []
        if result.get("status") in {"eligible", "ineligible", "skipped"}:
            cache_path = _persist_validation_cache(
                result=result,
                jobs=jobs,
                newly_whitelisted=result.get("company_id") in newly_whitelisted_ids,
            )
            result["cache_path"] = cache_path
        else:
            result["cache_path"] = None
        result["newly_whitelisted"] = result.get("company_id") in newly_whitelisted_ids


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--companies", required=True)
    parser.add_argument("--max-pages", type=int, default=1)
    parser.add_argument("--timeout", type=int, default=120)
    parser.add_argument("--out", required=True)
    parser.add_argument("--update-whitelist", action="store_true")
    parser.add_argument("--include-skipped", action="store_true")
    parser.add_argument("--mark-skipped", action="store_true")
    parser.add_argument(
        "--skip-reason",
        default="candidate career page is unavailable and no reliable company-owned job postings were found",
    )
    args = parser.parse_args()

    companies = [item.strip() for item in args.companies.split(",") if item.strip()]
    if args.mark_skipped:
        skipped_ids = set(update_skipped(companies, args.skip_reason))
        results = []
        for company_id in companies:
            config = COMPANY_CONFIGS[company_id]
            result = {
                "company_id": company_id,
                "company_name": config.company_name,
                "career_url": config.career_url,
                "status": "skipped",
                "generated_at": datetime.now().isoformat(),
                "elapsed_seconds": 0,
                "skip_reason": args.skip_reason,
                "stats": _stats([]),
                "jobs": [],
            }
            results.append(result)
            print(json.dumps({k: v for k, v in result.items() if k != "jobs"}, ensure_ascii=False), flush=True)
        report = {
            "generated_at": datetime.now().isoformat(),
            "max_pages": args.max_pages,
            "timeout": args.timeout,
            "results": results,
            "eligible_company_ids": [],
            "skipped_company_ids": sorted(skipped_ids),
        }
    else:
        report = asyncio.run(run(companies, args.max_pages, args.timeout, include_skipped=args.include_skipped))
    newly_whitelisted_ids: set[str] = set()

    if args.update_whitelist:
        newly_whitelisted_ids = set(update_whitelist(report["eligible_company_ids"]))

    persist_validation_results(report["results"], newly_whitelisted_ids)
    report["newly_whitelisted_ids"] = sorted(newly_whitelisted_ids)

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(str(out_path))


if __name__ == "__main__":
    main()
