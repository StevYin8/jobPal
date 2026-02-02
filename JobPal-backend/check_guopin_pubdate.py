#!/usr/bin/env python3
"""
检查国聘网 API 返回的数据结构，特别是发布时间字段

运行方式:
    python check_guopin_pubdate.py
"""
import asyncio
import json
import sys
from pathlib import Path

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent))

from playwright.async_api import async_playwright
from loguru import logger


async def check_guopin_api():
    """检查国聘网 API 返回的数据结构"""
    
    url = "https://www.iguopin.com/job/list?keyword=Python"
    
    print("=" * 80)
    print("检查国聘网 API 数据结构")
    print("=" * 80)
    
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        context = await browser.new_context(
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"
        )
        page = await context.new_page()
        
        # 存储拦截到的 API 响应
        api_responses = []
        
        async def handle_response(response):
            """拦截 API 响应"""
            try:
                # 只关心 JSON 响应
                content_type = response.headers.get('content-type', '')
                if 'application/json' not in content_type:
                    return
                
                # 只关心职位相关的 API
                if '/api/jobs/' in response.url:
                    data = await response.json()
                    api_responses.append({
                        'url': response.url,
                        'data': data
                    })
                    logger.info(f"拦截到 API: {response.url}")
            except Exception as e:
                logger.debug(f"处理响应失败: {e}")
        
        page.on('response', handle_response)
        
        # 访问页面
        print(f"\n1. 访问页面: {url}")
        await page.goto(url, wait_until='networkidle', timeout=30000)
        
        # 等待 API 响应
        print("2. 等待 API 响应...")
        await asyncio.sleep(5)
        
        # 分析拦截到的数据
        print(f"\n3. 分析拦截到的 {len(api_responses)} 个 API 响应")
        print("=" * 80)
        
        for i, resp in enumerate(api_responses, 1):
            print(f"\n【API {i}】{resp['url']}")
            print("-" * 80)
            
            data = resp['data']
            
            # 打印数据结构
            print(f"数据类型: {type(data)}")
            
            if isinstance(data, dict):
                print(f"顶层键: {list(data.keys())}")
                
                # 检查是否有职位列表
                if 'data' in data:
                    inner_data = data['data']
                    print(f"data 类型: {type(inner_data)}")
                    
                    if isinstance(inner_data, dict):
                        print(f"data 键: {list(inner_data.keys())}")
                        
                        # 检查是否有 list 字段
                        if 'list' in inner_data:
                            job_list = inner_data['list']
                            print(f"\n找到职位列表，共 {len(job_list)} 个职位")
                            
                            if job_list:
                                # 分析第一个职位的字段
                                first_job = job_list[0]
                                print(f"\n第一个职位的所有字段:")
                                print("-" * 40)
                                
                                for key, value in first_job.items():
                                    value_str = str(value)
                                    if len(value_str) > 100:
                                        value_str = value_str[:100] + "..."
                                    print(f"  {key}: {value_str}")
                                
                                # 重点检查时间相关字段
                                print(f"\n时间相关字段:")
                                print("-" * 40)
                                time_fields = [
                                    'pub_date', 'publish_date', 'published_at', 'created_at',
                                    'update_time', 'updated_at', 'post_time', 'release_time',
                                    'pub_time', 'publish_time', 'time', 'date',
                                    'create_time', 'scraped_at', 'crawled_at'
                                ]
                                
                                found_time_fields = []
                                for field in time_fields:
                                    if field in first_job:
                                        found_time_fields.append(field)
                                        print(f"  ✓ {field}: {first_job[field]}")
                                
                                if not found_time_fields:
                                    print("  ✗ 未找到明显的时间字段")
                                    print("\n  所有可能包含时间的字段:")
                                    for key, value in first_job.items():
                                        if any(t in key.lower() for t in ['time', 'date', 'at']):
                                            print(f"    {key}: {value}")
                                
                                # 保存完整的第一个职位数据
                                print(f"\n完整的第一个职位数据:")
                                print("=" * 80)
                                print(json.dumps(first_job, ensure_ascii=False, indent=2))
        
        # 测试详情页 API
        print("\n\n" + "=" * 80)
        print("4. 测试详情页 API")
        print("=" * 80)
        
        # 从列表中获取第一个职位的 ID
        if api_responses:
            for resp in api_responses:
                data = resp['data']
                if isinstance(data, dict) and 'data' in data:
                    inner_data = data['data']
                    if isinstance(inner_data, dict) and 'list' in inner_data:
                        job_list = inner_data['list']
                        if job_list:
                            first_job = job_list[0]
                            job_id = first_job.get('job_id')
                            
                            if job_id:
                                print(f"\n测试职位详情: job_id={job_id}")
                                
                                # 清空之前的响应
                                api_responses.clear()
                                
                                # 访问详情页
                                detail_url = f"https://www.iguopin.com/job/detail?id={job_id}"
                                print(f"访问: {detail_url}")
                                
                                await page.goto(detail_url, wait_until='domcontentloaded', timeout=30000)
                                await asyncio.sleep(5)
                                
                                # 分析详情页 API
                                print(f"\n拦截到 {len(api_responses)} 个详情页 API 响应")
                                
                                for i, resp in enumerate(api_responses, 1):
                                    if '/api/jobs/v1/info' in resp['url']:
                                        print(f"\n【详情 API】{resp['url']}")
                                        print("-" * 80)
                                        
                                        data = resp['data']
                                        if isinstance(data, dict) and 'data' in data:
                                            job_data = data['data']
                                            
                                            print(f"详情页字段:")
                                            for key in sorted(job_data.keys()):
                                                value = job_data[key]
                                                value_str = str(value)
                                                if len(value_str) > 100:
                                                    value_str = value_str[:100] + "..."
                                                print(f"  {key}: {value_str}")
                                            
                                            # 重点检查时间字段
                                            print(f"\n时间相关字段:")
                                            print("-" * 40)
                                            time_fields = [
                                                'pub_date', 'publish_date', 'published_at', 'created_at',
                                                'update_time', 'updated_at', 'post_time', 'release_time',
                                                'pub_time', 'publish_time', 'time', 'date',
                                                'create_time', 'scraped_at', 'crawled_at',
                                                'refresh_time', 'last_update_time'
                                            ]
                                            
                                            found = False
                                            for field in time_fields:
                                                if field in job_data:
                                                    found = True
                                                    print(f"  ✓ {field}: {job_data[field]}")
                                            
                                            if not found:
                                                print("  ✗ 未找到明显的时间字段")
                                                print("\n  所有可能包含时间的字段:")
                                                for key, value in job_data.items():
                                                    if any(t in key.lower() for t in ['time', 'date', 'at', 'refresh', 'update']):
                                                        print(f"    {key}: {value}")
                                
                                break
                        break
        
        await browser.close()
        
        print("\n" + "=" * 80)
        print("检查完成")
        print("=" * 80)


if __name__ == "__main__":
    asyncio.run(check_guopin_api())
