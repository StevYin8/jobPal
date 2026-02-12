#!/usr/bin/env python3
"""
二线互联网公司爬虫冒烟测试

验证公司爬虫配置，每家公司抽样 2 个职位抓取详情。
测试完成后可选择将抓取到的职位保存到数据库。

运行方式:
    # 直接运行（推荐）
    python tests/scraper/test_smoke_second_tier.py

    # 只跑部分公司
    python tests/scraper/test_smoke_second_tier.py --only zhihu,xiaohongshu

    # 通过 pytest
    COMPANY_SCRAPER_BATCH=1 python -m pytest tests/scraper/test_smoke_second_tier.py -v -s
"""
import asyncio
import argparse
import sys
import os
import time
from pathlib import Path
from typing import List, Dict, Any, Tuple

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent.parent))

# batch 模式下不连数据库
os.environ['COMPANY_SCRAPER_BATCH'] = '1'

from app.services.scraper.sources.company_configs import get_config_by_id
from app.services.scraper.sources.company_career_scraper import CompanyCareerScraper


# ============================================================================
# 待验证的公司列表
# ============================================================================
SMOKE_TEST_COMPANIES = [
    "zhihu",        # 知乎
    "xiaohongshu",  # 小红书
    "ctrip",        # 携程
    "beike",        # 贝壳找房
    "oppo",         # OPPO
    "vivo",         # vivo
    "weibo",        # 微博
    "qihoo360",     # 360
    "vipshop",      # 唯品会
]

# 每家公司抽样抓取详情的职位数
DETAIL_SAMPLE_SIZE = 2


def _quality_stats(jobs) -> Dict[str, Any]:
    """计算数据质量指标"""
    total = len(jobs)
    if total == 0:
        return {"total": 0, "has_title": 0, "has_url": 0, "has_city": 0, "has_desc": 0}

    return {
        "total": total,
        "has_title": sum(1 for j in jobs if getattr(j, "title", None)),
        "has_url": sum(1 for j in jobs if getattr(j, "url", None)),
        "has_city": sum(1 for j in jobs if getattr(j, "city", None)),
        "has_desc": sum(
            1 for j in jobs
            if getattr(j, "description", None) and len(j.description) > 50
        ),
    }


def _pct(num: int, den: int) -> str:
    if den <= 0:
        return "  -"
    return f"{num * 100 // den:3d}%"


def _print_job_detail(j, index: int, verbose: bool = False):
    """打印单个职位的详细信息

    Args:
        j: JobItem
        index: 序号
        verbose: True 时输出完整描述/要求等字段
    """
    url_mark = "✓" if j.url else "✗"
    desc_len = len(j.description) if j.description else 0
    req_len = len(j.job_requirements) if getattr(j, 'job_requirements', None) else 0
    print(
        f"      #{index}: {j.title[:45]:<45s} "
        f"URL:{url_mark}  "
        f"City:{(j.city or '-')[:12]:<12s}  "
        f"Desc:{desc_len}字  Req:{req_len}字"
    )
    # 额外元数据
    meta_parts = []
    if getattr(j, 'education_required', None):
        meta_parts.append(f"学历={j.education_required}")
    if getattr(j, 'experience_required', None):
        meta_parts.append(f"经验={j.experience_required}")
    if getattr(j, 'salary_raw', None):
        meta_parts.append(f"薪资={j.salary_raw}")
    if getattr(j, 'skills', None):
        meta_parts.append(f"技能={','.join(j.skills[:8])}")
    if meta_parts:
        print(f"             {' | '.join(meta_parts)}")

    if verbose:
        # 完整输出描述和要求
        if j.description:
            print(f"             ---- 职位描述 ({desc_len}字) ----")
            for line in j.description.splitlines():
                print(f"             {line}")
        if getattr(j, 'job_requirements', None):
            print(f"             ---- 任职要求 ({req_len}字) ----")
            for line in j.job_requirements.splitlines():
                print(f"             {line}")
        if getattr(j, 'job_responsibilities', None):
            resp_len = len(j.job_responsibilities)
            print(f"             ---- 岗位职责 ({resp_len}字) ----")
            for line in j.job_responsibilities.splitlines():
                print(f"             {line}")
    else:
        if j.description and desc_len > 0:
            print(f"             描述: {j.description[:120]}...")


async def run_smoke_test(
    company_ids: List[str],
    timeout_per_company: int = 120,
) -> Tuple[Dict, List]:
    """
    对指定公司执行冒烟测试，每家公司抽样 2 个职位抓取详情。

    Returns:
        (results, all_detail_jobs)
        results: {"success": [...], "zero": [...], "failed": [...]}
        all_detail_jobs: 所有成功抓取到详情的职位列表 (JobItem)
    """
    results = {
        "success": [],   # (company_id, name, stats)
        "zero": [],      # (company_id, name)
        "failed": [],    # (company_id, name, error)
    }
    # 收集所有抽样抓取了详情的职位（用于最后保存）
    all_detail_jobs = []

    total = len(company_ids)
    print(f"\n{'=' * 72}")
    print(f"  冒烟测试: {total} 家公司 (每家抽样 {DETAIL_SAMPLE_SIZE} 个职位抓取详情)")
    print(f"{'=' * 72}")

    for idx, company_id in enumerate(company_ids, 1):
        config = get_config_by_id(company_id)
        if not config:
            results["failed"].append((company_id, company_id, "config not found"))
            print(f"\n[{idx}/{total}] {company_id:15s} -> ❌ 配置不存在")
            continue

        name = config.company_name
        print(f"\n[{idx}/{total}] {name} ({company_id})")
        print(f"         URL: {config.career_url}")
        print(f"        类型: {config.page_type.value}")

        scraper = config.create_scraper(headless=True)
        t0 = time.time()

        try:
            # 1) 抓取职位列表
            jobs = await asyncio.wait_for(
                scraper.fetch_all_jobs(max_pages=1, fetch_details=False),
                timeout=timeout_per_company,
            )

            # 2) 抽样抓取详情页
            detail_count = 0
            if jobs:
                sample_jobs = [j for j in jobs if j.url][:DETAIL_SAMPLE_SIZE]
                for sj in sample_jobs:
                    try:
                        detail = await asyncio.wait_for(
                            scraper.fetch_job_detail(sj.url),
                            timeout=45,
                        )
                        if detail:
                            if detail.description:
                                sj.description = detail.description
                            if detail.job_requirements:
                                sj.job_requirements = detail.job_requirements
                            if getattr(detail, 'job_responsibilities', None):
                                sj.job_responsibilities = detail.job_responsibilities
                            if detail.city and not sj.city:
                                sj.city = detail.city
                            if getattr(detail, 'education_required', None) and not getattr(sj, 'education_required', None):
                                sj.education_required = detail.education_required
                            if getattr(detail, 'experience_required', None) and not getattr(sj, 'experience_required', None):
                                sj.experience_required = detail.experience_required
                            if getattr(detail, 'salary_raw', None) and not getattr(sj, 'salary_raw', None):
                                sj.salary_raw = detail.salary_raw
                            detail_count += 1
                            all_detail_jobs.append(sj)
                    except Exception as de:
                        print(f"      详情抓取失败: {sj.title[:20]} -> {str(de)[:60]}")

            elapsed = time.time() - t0
            stats = _quality_stats(jobs)

            if stats["total"] <= 0:
                results["zero"].append((company_id, name))
                api_count = len(getattr(scraper, '_captured_api_responses', []) or [])
                print(f"  -> ⚠️  0 个职位 (API拦截={api_count}条, {elapsed:.1f}s)")
            else:
                results["success"].append((company_id, name, stats))
                print(
                    f"  -> ✅ 职位={stats['total']:3d}  "
                    f"title={_pct(stats['has_title'], stats['total'])}  "
                    f"url={_pct(stats['has_url'], stats['total'])}  "
                    f"city={_pct(stats['has_city'], stats['total'])}  "
                    f"desc={_pct(stats['has_desc'], stats['total'])}  "
                    f"detail={detail_count}/{DETAIL_SAMPLE_SIZE}  "
                    f"({elapsed:.1f}s)"
                )

                # 打印抽样职位详情
                for i, j in enumerate(
                    [j for j in jobs if j in all_detail_jobs][:DETAIL_SAMPLE_SIZE], 1
                ):
                    _print_job_detail(j, i, verbose=True)

        except asyncio.TimeoutError:
            elapsed = time.time() - t0
            results["failed"].append((company_id, name, f"timeout ({timeout_per_company}s)"))
            print(f"  -> ❌ 超时 ({elapsed:.1f}s)")

        except Exception as e:
            elapsed = time.time() - t0
            results["failed"].append((company_id, name, str(e)[:120]))
            print(f"  -> ❌ 异常: {str(e)[:100]} ({elapsed:.1f}s)")

        finally:
            await scraper.close()

        # 节流
        await asyncio.sleep(2)

    # ======================== 汇总报告 ========================
    print(f"\n{'=' * 72}")
    print("  冒烟测试汇总")
    print(f"{'=' * 72}")
    print(f"  ✅ 成功: {len(results['success'])} 家")
    print(f"  ⚠️  0条: {len(results['zero'])} 家")
    print(f"  ❌ 失败: {len(results['failed'])} 家")
    print(f"  📝 抽样详情: {len(all_detail_jobs)} 个职位")

    if results["success"]:
        print(f"\n  --- ✅ 成功 ---")
        for cid, name, stats in results["success"]:
            print(
                f"  {name:10s} ({cid:15s}): "
                f"jobs={stats['total']:3d}  "
                f"url={_pct(stats['has_url'], stats['total'])}  "
                f"city={_pct(stats['has_city'], stats['total'])}  "
                f"desc={_pct(stats['has_desc'], stats['total'])}"
            )

    if results["zero"]:
        print(f"\n  --- ⚠️  0条结果 (需要排查) ---")
        for cid, name in results["zero"]:
            cfg = get_config_by_id(cid)
            print(f"  {name:10s} ({cid:15s}): {cfg.career_url if cfg else '?'}")

    if results["failed"]:
        print(f"\n  --- ❌ 失败 (需要排查) ---")
        for item in results["failed"]:
            cid, name = item[0], item[1]
            err = item[2] if len(item) > 2 else "unknown"
            print(f"  {name:10s} ({cid:15s}): {err[:80]}")

    print(f"\n{'=' * 72}\n")

    return results, all_detail_jobs


def save_jobs_to_db(jobs: List) -> int:
    """通过 SSH 隧道将职位保存到数据库。

    复用 CompanyCareerScraper 的 DB 连接逻辑（自动读取 Settings 中的 SSH 配置）。
    """
    if not jobs:
        print("  没有可保存的职位")
        return 0

    # 用第一个可用的公司配置创建 scraper 实例（只是为了复用 DB 连接逻辑）
    first_company = jobs[0].company if jobs else None
    config = None
    for cid in SMOKE_TEST_COMPANIES:
        config = get_config_by_id(cid)
        if config:
            break
    if not config:
        print("  ❌ 找不到任何公司配置")
        return 0

    scraper = CompanyCareerScraper(config=config, headless=True)
    try:
        saved = asyncio.run(scraper.save_jobs_to_db(jobs))
        return saved
    except Exception as e:
        print(f"  ❌ 保存失败: {e}")
        return 0


# ============================================================================
# pytest 入口
# ============================================================================
def test_smoke_second_tier():
    """pytest 入口 — 可以通过 COMPANY_SCRAPER_BATCH=1 启用"""
    if os.environ.get('COMPANY_SCRAPER_BATCH') != '1':
        return

    results, _ = asyncio.run(run_smoke_test(SMOKE_TEST_COMPANIES))


# ============================================================================
# 命令行入口
# ============================================================================
def main():
    parser = argparse.ArgumentParser(description="二线互联网公司爬虫冒烟测试")
    parser.add_argument(
        "--only",
        type=str,
        default=None,
        help="只测试指定公司 (逗号分隔), 如: --only zhihu,xiaohongshu",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=120,
        help="每个公司的超时时间 (秒, 默认 120)",
    )
    args = parser.parse_args()

    if args.only:
        company_ids = [x.strip() for x in args.only.split(",") if x.strip()]
    else:
        company_ids = SMOKE_TEST_COMPANIES

    results, all_detail_jobs = asyncio.run(run_smoke_test(
        company_ids,
        timeout_per_company=args.timeout,
    ))

    # 测试完成后，提示是否保存到数据库
    if all_detail_jobs:
        # 统计有描述的职位数
        with_desc = sum(1 for j in all_detail_jobs
                        if j.description and len(j.description) > 50)
        print(f"  共有 {len(all_detail_jobs)} 个抽样职位（{with_desc} 个有描述）")
        print(f"  来自: {', '.join(sorted(set(j.company for j in all_detail_jobs)))}")
        print()

        for i, j in enumerate(all_detail_jobs, 1):
            desc_len = len(j.description) if j.description else 0
            req_len = len(j.job_requirements) if getattr(j, 'job_requirements', None) else 0
            edu = getattr(j, 'education_required', None) or '-'
            exp = getattr(j, 'experience_required', None) or '-'
            print(
                f"  {i:2d}. [{j.company}] {j.title[:40]}"
                f"  | {j.city or '-'}"
                f"  | desc={desc_len}字"
                f"  | req={req_len}字"
                f"  | 学历={edu}  经验={exp}"
                f"  | {j.url[:50] if j.url else '-'}..."
            )
        print()

        try:
            answer = input("  是否将这些职位保存到数据库？(y/N): ").strip().lower()
        except (EOFError, KeyboardInterrupt):
            answer = "n"

        if answer == "y":
            print(f"\n  正在通过 SSH 隧道连接数据库...")
            saved = save_jobs_to_db(all_detail_jobs)
            print(f"  ✅ 成功保存 {saved}/{len(all_detail_jobs)} 个职位到数据库")
        else:
            print("  跳过保存")
    else:
        print("  没有抽样到有详情的职位，跳过保存")


if __name__ == "__main__":
    main()
