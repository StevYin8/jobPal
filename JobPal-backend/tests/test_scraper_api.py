#!/usr/bin/env python3
"""
通过 API 测试爬虫功能（适合本地测试）

运行: python3 tests/test_scraper_api.py
"""
import requests
import json
import time
from typing import Optional

# 配置
API_BASE_URL = "http://47.97.69.177:8000"  # 你的线上服务器地址
# API_BASE_URL = "http://localhost:8000"  # 本地测试时使用


def test_trigger_scraper():
    """触发爬虫任务"""
    print("=" * 60)
    print("触发爬虫任务")
    print("=" * 60)
    
    # 询问参数
    try:
        pages = input("爬取页数 [1-20, 默认2]: ").strip()
        max_pages = int(pages) if pages else 2
        max_pages = min(max(1, max_pages), 20)
    except:
        max_pages = 2
    
    print(f"\n正在触发爬虫任务（{max_pages}页）...")
    print("-" * 40)
    
    try:
        response = requests.post(
            f"{API_BASE_URL}/api/admin/scraper/trigger",
            json={
                "source": "v2ex",
                "max_pages": max_pages,
                "fetch_details": True,
                "save_to_db": True
            },
            timeout=300  # 5分钟超时
        )
        
        if response.status_code == 200:
            result = response.json()
            print(f"\n✅ 爬取成功！")
            print(f"  - 总职位数: {result.get('total_jobs', 0)}")
            print(f"  - 新增职位: {result.get('new_jobs', 0)}")
            print(f"  - 更新职位: {result.get('updated_jobs', 0)}")
            print(f"  - 耗时: {result.get('duration_seconds', 0):.1f}秒")
            return result
        else:
            print(f"\n❌ 请求失败: {response.status_code}")
            print(f"  {response.text}")
            return None
    except requests.exceptions.Timeout:
        print("\n⏱️ 请求超时（可能爬取时间较长）")
        print("  建议：减少页数或稍后查询数据库")
        return None
    except Exception as e:
        print(f"\n❌ 错误: {e}")
        return None


def test_query_jobs(keyword: Optional[str] = None, city: Optional[str] = None):
    """查询职位"""
    print("=" * 60)
    print("查询职位")
    print("=" * 60)
    
    params = {
        "page": 1,
        "page_size": 10,
        "days": 30
    }
    
    if keyword:
        params["keyword"] = keyword
    if city:
        params["city"] = city
    
    print(f"\n查询参数: {params}")
    print("-" * 40)
    
    try:
        response = requests.get(
            f"{API_BASE_URL}/api/jobs/search",
            params=params,
            timeout=30
        )
        
        if response.status_code == 200:
            result = response.json()
            print(f"\n找到 {result.get('total', 0)} 个职位\n")
            
            for i, job in enumerate(result.get('items', []), 1):
                print(f"【{i}】{job.get('title')} @ {job.get('company', '未知')}")
                print(f"    城市: {job.get('city', '未知')} | 来源: {job.get('source')}")
                if job.get('salary_min') and job.get('salary_max'):
                    print(f"    薪资: {job['salary_min']//1000}k - {job['salary_max']//1000}k")
                print(f"    链接: {job.get('url')}")
                print()
            
            return result
        else:
            print(f"\n❌ 请求失败: {response.status_code}")
            print(f"  {response.text}")
            return None
    except Exception as e:
        print(f"\n❌ 错误: {e}")
        return None


def test_get_stats():
    """获取统计信息"""
    print("=" * 60)
    print("数据库统计")
    print("=" * 60)
    
    try:
        response = requests.get(
            f"{API_BASE_URL}/api/jobs/stats",
            timeout=30
        )
        
        if response.status_code == 200:
            stats = response.json()
            print(f"\n数据库统计:")
            print(f"  总职位数: {stats.get('total_jobs', 0)}")
            print(f"  有效职位: {stats.get('active_jobs', 0)}")
            print(f"  远程职位: {stats.get('remote_jobs', 0)}")
            
            if stats.get('jobs_by_source'):
                print(f"\n  来源分布:")
                for source, count in stats['jobs_by_source'].items():
                    print(f"    {source}: {count}")
            
            if stats.get('jobs_by_city'):
                print(f"\n  城市分布（前10）:")
                cities = list(stats['jobs_by_city'].items())[:10]
                for city, count in cities:
                    print(f"    {city}: {count}")
            
            if stats.get('avg_salary_min'):
                print(f"\n  平均薪资: {stats['avg_salary_min']:.0f} - {stats['avg_salary_max']:.0f}")
            
            return stats
        else:
            print(f"\n❌ 请求失败: {response.status_code}")
            print(f"  {response.text}")
            return None
    except Exception as e:
        print(f"\n❌ 错误: {e}")
        return None


def test_health_check():
    """健康检查"""
    print("=" * 60)
    print("服务健康检查")
    print("=" * 60)
    
    try:
        response = requests.get(f"{API_BASE_URL}/health", timeout=10)
        
        if response.status_code == 200:
            result = response.json()
            print(f"\n✅ 服务正常")
            print(f"  状态: {result.get('status')}")
            print(f"  数据库: {result.get('database')}")
            return result
        else:
            print(f"\n❌ 服务异常: {response.status_code}")
            return None
    except Exception as e:
        print(f"\n❌ 无法连接到服务: {e}")
        return None


def main():
    """主菜单"""
    print("\n" + "=" * 60)
    print("JobPal 爬虫 API 测试工具")
    print("=" * 60)
    print(f"API 地址: {API_BASE_URL}")
    print("""
选择要运行的测试:

  1. 健康检查
  2. 获取数据库统计
  3. 查询职位列表
  4. 触发爬虫任务 ⚠️
  
  0. 退出
""")
    
    while True:
        try:
            choice = input("请选择 [0-4]: ").strip()
            
            if choice == "0":
                print("退出")
                break
            elif choice == "1":
                test_health_check()
            elif choice == "2":
                test_get_stats()
            elif choice == "3":
                keyword = input("关键词（可选，回车跳过）: ").strip() or None
                city = input("城市（可选，回车跳过）: ").strip() or None
                test_query_jobs(keyword, city)
            elif choice == "4":
                confirm = input("这会在服务器上运行爬虫，确认? [y/N]: ").strip().lower()
                if confirm == 'y':
                    test_trigger_scraper()
                else:
                    print("已取消")
            else:
                print("无效选择")
            
            print("\n")
        except KeyboardInterrupt:
            print("\n退出")
            break
        except Exception as e:
            print(f"\n❌ 错误: {e}")
            import traceback
            traceback.print_exc()


if __name__ == "__main__":
    main()
