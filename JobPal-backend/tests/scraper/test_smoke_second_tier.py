#!/usr/bin/env python3
"""
二线互联网公司爬虫冒烟测试

验证占位符配置的公司（zhihu, xiaohongshu, ctrip, beike, oppo, vivo, weibo, qihoo360, vipshop）
核心检查项：
  1. 页面能否正常加载（不被反爬/Cloudflare 拦截）
  2. API 拦截能否捕获到数据
  3. 能否解析出有 title 和 URL 的职位

运行方式:
    # 直接运行（推荐）
    python tests/scraper/test_smoke_second_tier.py

    # 通过 pytest（需设置环境变量）
    COMPANY_SCRAPER_BATCH=1 python -m pytest tests/scraper/test_smoke_second_tier.py -v -s

    # 只跑部分公司
    python tests/scraper/test_smoke_second_tier.py --only zhihu,xiaohongshu
"""
import asyncio
import argparse
import sys
import os
import time
from pathlib import Path
from typing import List, Dict, Any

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


async def run_smoke_test(company_ids: List[str], timeout_per_company: int = 120):
    """
    对指定公司执行冒烟测试

    Returns:
        results dict: {"success": [...], "zero": [...], "failed": [...]}
    """
    results = {
        "success": [],   # (company_id, name, stats)
        "zero": [],      # (company_id, name)
        "failed": [],    # (company_id, name, error)
    }

    total = len(company_ids)
    print(f"\n{'=' * 72}")
    print(f"  冒烟测试: {total} 家公司")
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
            # 给每个公司一个总超时
            jobs = await asyncio.wait_for(
                scraper.fetch_all_jobs(max_pages=1, fetch_details=False),
                timeout=timeout_per_company,
            )
            elapsed = time.time() - t0
            stats = _quality_stats(jobs)

            # 检查 API 拦截数据量
            api_count = len(getattr(scraper, '_captured_api_responses', []) or [])

            if stats["total"] <= 0:
                results["zero"].append((company_id, name))
                print(f"  -> ⚠️  0 个职位 (API拦截={api_count}条, {elapsed:.1f}s)")
            else:
                results["success"].append((company_id, name, stats))
                print(
                    f"  -> ✅ 职位={stats['total']:3d}  "
                    f"title={_pct(stats['has_title'], stats['total'])}  "
                    f"url={_pct(stats['has_url'], stats['total'])}  "
                    f"city={_pct(stats['has_city'], stats['total'])}  "
                    f"desc={_pct(stats['has_desc'], stats['total'])}  "
                    f"({elapsed:.1f}s)"
                )

                # 打印前 3 个职位样本
                for i, j in enumerate(jobs[:3], 1):
                    url_mark = "✓" if j.url else "✗"
                    print(
                        f"      #{i}: {j.title[:40]:<40s} "
                        f"URL:{url_mark}  "
                        f"City:{(j.city or '-')[:10]}"
                    )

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
            config = get_config_by_id(cid)
            print(f"  {name:10s} ({cid:15s}): {config.career_url if config else '?'}")

    if results["failed"]:
        print(f"\n  --- ❌ 失败 (需要排查) ---")
        for item in results["failed"]:
            cid, name = item[0], item[1]
            err = item[2] if len(item) > 2 else "unknown"
            print(f"  {name:10s} ({cid:15s}): {err[:80]}")

    # 给出可以加入定时任务的建议
    if results["success"]:
        ready_ids = [cid for cid, _, stats in results["success"]
                     if stats["has_url"] > stats["total"] * 0.3]
        if ready_ids:
            print(f"\n  --- 💡 建议加入定时任务 ---")
            print(f"  以下公司 URL 覆盖率 > 30%, 可以加入 ENABLED_COMPANIES:")
            print(f'  {ready_ids}')

    print(f"\n{'=' * 72}\n")

    return results


# ============================================================================
# pytest 入口
# ============================================================================
def test_smoke_second_tier():
    """pytest 入口 — 可以通过 COMPANY_SCRAPER_BATCH=1 启用"""
    if os.environ.get('COMPANY_SCRAPER_BATCH') != '1':
        # 默认不在 pytest 中运行（避免 CI 中跑太久）
        return

    results = asyncio.run(run_smoke_test(SMOKE_TEST_COMPANIES))

    # 不 assert 全部通过，只报告（因为这些公司还没验证过）
    # 如果需要严格模式，取消下面的注释：
    # assert len(results["failed"]) == 0, f"failed: {results['failed']}"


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

    asyncio.run(run_smoke_test(company_ids, timeout_per_company=args.timeout))


if __name__ == "__main__":
    main()
