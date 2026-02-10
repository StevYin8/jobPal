#!/usr/bin/env python3
"""
定时任务测试工具

测试所有爬虫的定时任务功能：
1. V2EX 定时任务
2. 电鸭 定时任务
3. 国聘 定时任务
4. 公司 定时任务

运行方式:
    python tests/scraper/test_scheduled_tasks.py
"""
import asyncio
import sys
import os
from pathlib import Path
from datetime import datetime

# 添加项目路径
sys.path.insert(0, str(Path(__file__).parent.parent.parent))

# 🔧 加载 .env 文件（必须在最开始）
from dotenv import load_dotenv
load_dotenv()

# ⚠️ 重要：在导入任何 app 模块之前，先设置环境变量确保 SSH 隧道配置生效
# 这必须在任何 get_settings() 调用之前执行
os.environ.setdefault('USE_SSH_TUNNEL', 'true')
os.environ.setdefault('SSH_HOST', '120.55.96.42')
os.environ.setdefault('SSH_PORT', '22')
os.environ.setdefault('SSH_USER', 'root')
os.environ.setdefault('SSH_PKEY', '/Users/stev/.ssh/github_actions_deploy')
os.environ.setdefault('SSH_PASSPHRASE', 'Stev970425@')
os.environ.setdefault('DB_URL', 'mysql+pymysql://stevyin8:Stev970425%40@rm-bp1dk0emp38whi3z39o.mysql.rds.aliyuncs.com:3306/jobpal-backend')

# 清除配置缓存（如果之前有其他代码加载过）
from app.config import get_settings
get_settings.cache_clear()

from loguru import logger


def get_db_connection_with_tunnel():
    """
    获取带 SSH 隧道支持的数据库连接
    
    Returns:
        tuple: (connection, ssh_tunnel) 或 (None, None)
    """
    try:
        import pymysql
        from sshtunnel import SSHTunnelForwarder
        
        settings = get_settings()
        
        # Parse connection string
        url = settings.db_url.replace("mysql+pymysql://", "")
        user_pass, host_db = url.split("@")
        user, password = user_pass.split(":", 1)
        password = password.replace("%40", "@")
        host_port, database = host_db.split("/", 1)
        if ":" in host_port:
            host, port = host_port.split(":")
            port = int(port)
        else:
            host = host_port
            port = 3306
        
        ssh_tunnel = None
        connect_host = host
        connect_port = port
        
        # 创建 SSH 隧道
        if settings.use_ssh_tunnel:
            try:
                logger.info(f"Creating SSH tunnel to {settings.ssh_host}:{settings.ssh_port}...")
                ssh_tunnel = SSHTunnelForwarder(
                    (settings.ssh_host, settings.ssh_port),
                    ssh_username=settings.ssh_user,
                    ssh_pkey=settings.ssh_pkey,
                    ssh_private_key_password=settings.ssh_passphrase,
                    remote_bind_address=(host, port),
                    local_bind_address=('127.0.0.1', 0)
                )
                ssh_tunnel.start()
                connect_host = '127.0.0.1'
                connect_port = ssh_tunnel.local_bind_port
                logger.info(f"SSH tunnel established, local port: {connect_port}")
            except Exception as e:
                logger.error(f"Failed to create SSH tunnel: {e}")
                if ssh_tunnel:
                    try:
                        ssh_tunnel.stop()
                    except:
                        pass
                return None, None
        
        # 创建数据库连接
        conn = pymysql.connect(
            host=connect_host,
            port=connect_port,
            user=user,
            password=password,
            database=database,
            charset='utf8mb4',
            connect_timeout=30,
            read_timeout=300,
            write_timeout=300,
            autocommit=False
        )
        
        return conn, ssh_tunnel
        
    except Exception as e:
        logger.error(f"Failed to create DB connection: {e}")
        return None, None


def print_header(title: str):
    """打印标题"""
    print("\n" + "=" * 60)
    print(title)
    print("=" * 60)


def print_menu():
    """打印主菜单"""
    print_header("定时任务测试工具")
    print("""
选择要测试的定时任务:

  1. 测试 V2EX 定时任务
     - 抓取 V2EX 招聘板块最新职位
     - 使用 Playwright 深度解析
     
  2. 测试电鸭定时任务
     - 抓取电鸭社区最新职位
     - 使用 Playwright 滚动加载
     
  3. 测试国聘定时任务 ✨
     - 抓取国聘网最新职位
     - 智能停止 + 批量处理
     
  4. 测试公司定时任务
     - 抓取公司官网招聘页面
     - 支持多个公司并发抓取
     
  5. 测试所有定时任务
     - 依次运行所有爬虫
     
  0. 退出
""")


async def test_v2ex_task():
    """测试 1: V2EX 定时任务"""
    print_header("测试 V2EX 定时任务")
    
    ssh_tunnel = None
    conn = None
    
    try:
        from app.services.scraper.sources.v2ex import V2EXScraper
        import pymysql
        
        # 创建带 SSH 隧道的数据库连接
        logger.info("创建数据库连接（支持 SSH 隧道）...")
        conn, ssh_tunnel = get_db_connection_with_tunnel()
        
        if conn is None:
            logger.error("无法创建数据库连接")
            return False
        
        # 创建爬虫日志（使用直接连接）
        try:
            with conn.cursor() as cursor:
                cursor.execute(
                    """INSERT INTO job_scrape_logs (source, status, started_at)
                       VALUES (%s, %s, %s)""",
                    ('v2ex', 'running', datetime.now())
                )
                conn.commit()
                log_id = cursor.lastrowid
                logger.info(f"✅ 成功创建 scrape log: {log_id}")
        except Exception as e:
            logger.error(f"Failed to create scrape log: {e}")
            raise
        
        logger.info("开始测试 V2EX 定时任务...")
        logger.info("  - 抓取页数: 3")
        logger.info("  - 深度解析: 是")
        
        scraper = V2EXScraper()
        
        stats = {
            "total_found": 0,
            "saved": 0,
            "failed": 0,
        }
        
        start_time = datetime.now()
        
        try:
            # 抓取 3 页测试
            max_pages = 3
            all_jobs = []
            
            for page in range(1, max_pages + 1):
                logger.info(f"\n第 {page}/{max_pages} 页")
                
                jobs = await scraper.fetch_job_list(page=page)
                
                if not jobs:
                    logger.info("没有更多职位")
                    break
                
                stats["total_found"] += len(jobs)
                logger.info(f"找到 {len(jobs)} 个职位")
                
                # 抓取详情
                for i, job in enumerate(jobs, 1):
                    try:
                        logger.info(f"  [{i}/{len(jobs)}] {job.title[:40]}...")
                        detail = await scraper.fetch_job_detail(job.url)
                        if detail:
                            all_jobs.append(detail)
                        await asyncio.sleep(1)
                    except Exception as e:
                        stats["failed"] += 1
                        logger.error(f"    错误: {e}")
                
                await asyncio.sleep(2)
            
            # 保存到数据库
            if all_jobs:
                saved_count = await scraper.save_jobs_to_db(all_jobs)
                stats["saved"] = saved_count
                logger.info(f"\n💾 保存 {saved_count} 个职位到数据库")
            
            await scraper.close()
            
            # 更新日志
            end_time = datetime.now()
            duration = int((end_time - start_time).total_seconds())
            
            try:
                with conn.cursor() as cursor:
                    cursor.execute(
                        """UPDATE job_scrape_logs 
                           SET status = %s, total_found = %s, new_added = %s, failed = %s,
                               finished_at = %s, duration_seconds = %s
                           WHERE id = %s""",
                        ('completed', stats['total_found'], stats['saved'], stats['failed'],
                         end_time, duration, log_id)
                    )
                    conn.commit()
                    logger.info("✅ 成功更新 scrape log")
            except Exception as e:
                logger.error(f"Failed to update scrape log: {e}")
            
            # 打印统计
            print_header("V2EX 测试完成")
            print(f"找到职位: {stats['total_found']}")
            print(f"保存职位: {stats['saved']}")
            print(f"失败: {stats['failed']}")
            print(f"耗时: {duration} 秒")
            
            return True
            
        except Exception as e:
            logger.error(f"V2EX 测试失败: {e}", exc_info=True)
            
            # 更新日志为失败
            try:
                with conn.cursor() as cursor:
                    cursor.execute(
                        """UPDATE job_scrape_logs 
                           SET status = %s, error_message = %s, finished_at = %s
                           WHERE id = %s""",
                        ('failed', str(e), datetime.now(), log_id)
                    )
                    conn.commit()
            except Exception as update_error:
                logger.error(f"Failed to update error log: {update_error}")
            
            return False
            
    except Exception as e:
        logger.error(f"V2EX 测试出错: {e}", exc_info=True)
        return False
    finally:
        # 清理资源
        if conn:
            try:
                conn.close()
            except:
                pass
        if ssh_tunnel:
            try:
                ssh_tunnel.stop()
                logger.info("SSH tunnel closed")
            except:
                pass


async def test_eleduck_task():
    """测试 2: 电鸭定时任务"""
    print_header("测试电鸭定时任务")
    
    ssh_tunnel = None
    conn = None
    
    try:
        from app.services.scraper.sources.eleduck_playwright import EleduckPlaywrightScraper
        import pymysql
        
        # 创建带 SSH 隧道的数据库连接
        logger.info("创建数据库连接（支持 SSH 隧道）...")
        conn, ssh_tunnel = get_db_connection_with_tunnel()
        
        if conn is None:
            logger.error("无法创建数据库连接")
            return False
        
        # 创建爬虫日志（使用直接连接）
        try:
            with conn.cursor() as cursor:
                cursor.execute(
                    """INSERT INTO job_scrape_logs (source, status, started_at)
                       VALUES (%s, %s, %s)""",
                    ('eleduck', 'running', datetime.now())
                )
                conn.commit()
                log_id = cursor.lastrowid
                logger.info(f"✅ 成功创建 scrape log: {log_id}")
        except Exception as e:
            logger.error(f"Failed to create scrape log: {e}")
            raise
        
        logger.info("开始测试电鸭定时任务...")
        logger.info("  - 滚动次数: 3")
        logger.info("  - 深度解析: 是")
        logger.info("  - 检查重复: 是")
        
        scraper = EleduckPlaywrightScraper(headless=False, use_camoufox=True)  # 使用 Camoufox 反检测浏览器绕过 Cloudflare
        
        stats = {
            "total_found": 0,
            "saved": 0,
            "failed": 0,
        }
        
        start_time = datetime.now()
        
        try:
            # 抓取 3 次滚动测试
            max_scrolls = 3
            all_jobs = []
            
            for scroll in range(1, max_scrolls + 1):
                logger.info(f"\n第 {scroll}/{max_scrolls} 次滚动")
                
                jobs = await scraper.fetch_job_list(
                    page=scroll,
                    fetch_detail=True,
                    check_duplicate=True,
                    save_batch_size=0,  # 不自动保存
                )
                
                if not jobs:
                    logger.info("没有更多新职位")
                    break
                
                stats["total_found"] += len(jobs)
                all_jobs.extend(jobs)
                logger.info(f"找到 {len(jobs)} 个新职位")
                
                await asyncio.sleep(2)
            
            # 保存到数据库
            if all_jobs:
                saved_count = await scraper.save_jobs_to_db(all_jobs)
                stats["saved"] = saved_count
                logger.info(f"\n💾 保存 {saved_count} 个职位到数据库")
            
            await scraper.close()
            
            # 更新日志（先 ping 防止连接超时断开）
            end_time = datetime.now()
            duration = int((end_time - start_time).total_seconds())
            
            try:
                conn.ping(reconnect=True)
                with conn.cursor() as cursor:
                    cursor.execute(
                        """UPDATE job_scrape_logs 
                           SET status = %s, total_found = %s, new_added = %s, failed = %s,
                               finished_at = %s, duration_seconds = %s
                           WHERE id = %s""",
                        ('completed', stats['total_found'], stats['saved'], stats['failed'],
                         end_time, duration, log_id)
                    )
                    conn.commit()
                    logger.info("✅ 成功更新 scrape log")
            except Exception as e:
                logger.error(f"Failed to update scrape log: {e}")
            
            # 打印统计
            print_header("电鸭测试完成")
            print(f"找到职位: {stats['total_found']}")
            print(f"保存职位: {stats['saved']}")
            print(f"失败: {stats['failed']}")
            print(f"耗时: {duration} 秒")
            
            return True
            
        except Exception as e:
            logger.error(f"电鸭测试失败: {e}", exc_info=True)
            
            # 更新日志为失败
            try:
                conn.ping(reconnect=True)
                with conn.cursor() as cursor:
                    cursor.execute(
                        """UPDATE job_scrape_logs 
                           SET status = %s, error_message = %s, finished_at = %s
                           WHERE id = %s""",
                        ('failed', str(e), datetime.now(), log_id)
                    )
                    conn.commit()
            except Exception as update_error:
                logger.error(f"Failed to update error log: {update_error}")
            
            return False
            
    except Exception as e:
        logger.error(f"电鸭测试出错: {e}", exc_info=True)
        return False
    finally:
        # 清理资源
        if conn:
            try:
                conn.close()
            except:
                pass
        if ssh_tunnel:
            try:
                ssh_tunnel.stop()
                logger.info("SSH tunnel closed")
            except:
                pass


async def test_guopin_task():
    """测试 3: 国聘定时任务"""
    print_header("测试国聘定时任务")
    
    ssh_tunnel = None
    conn = None
    
    try:
        from app.services.scraper.sources.guopin import GuoPinScraper
        import pymysql
        
        # 创建带 SSH 隧道的数据库连接
        logger.info("创建数据库连接（支持 SSH 隧道）...")
        conn, ssh_tunnel = get_db_connection_with_tunnel()
        
        if conn is None:
            logger.error("无法创建数据库连接")
            return False
        
        # 创建爬虫日志（使用直接连接）
        try:
            with conn.cursor() as cursor:
                cursor.execute(
                    """INSERT INTO job_scrape_logs (source, status, started_at)
                       VALUES (%s, %s, %s)""",
                    ('guopin', 'running', datetime.now())
                )
                conn.commit()
                log_id = cursor.lastrowid
                logger.info(f"✅ 成功创建 scrape log: {log_id}")
        except Exception as e:
            logger.error(f"Failed to create scrape log: {e}")
            raise
        
        logger.info("开始测试国聘定时任务...")
        logger.info("  - 最大页数: 5")
        logger.info("  - 批量大小: 10")
        logger.info("  - 停止条件: 连续 3 页无新数据")
        
        scraper = GuoPinScraper()
        
        stats = {
            "total_found": 0,
            "already_exists": 0,
            "to_fetch": 0,
            "fetched": 0,
            "saved": 0,
            "failed": 0,
            "pages_processed": 0,
        }
        
        max_pages = 5
        batch_size = 10
        max_consecutive_empty = 3
        consecutive_empty_pages = 0
        
        start_time = datetime.now()
        
        try:
            for page in range(1, max_pages + 1):
                logger.info(f"\n{'='*60}")
                logger.info(f"第 {page}/{max_pages} 页")
                logger.info(f"{'='*60}")
                
                # 1. 获取职位列表
                jobs = await scraper.fetch_job_list(page=page, page_size=20)
                
                if not jobs:
                    logger.info("没有更多职位")
                    break
                
                stats["total_found"] += len(jobs)
                stats["pages_processed"] = page
                logger.info(f"找到 {len(jobs)} 个职位")
                
                # 2. 检查数据库，过滤已存在的职位
                job_urls = [job.url for job in jobs]
                existing_urls = await scraper.check_existing_jobs(job_urls)
                
                new_jobs = [job for job in jobs if job.url not in existing_urls]
                stats["already_exists"] += len(existing_urls)
                
                logger.info(f"过滤后: {len(new_jobs)} 个新职位")
                
                if not new_jobs:
                    consecutive_empty_pages += 1
                    logger.info(f"⚠️  本页没有新职位 (连续 {consecutive_empty_pages}/{max_consecutive_empty} 页)")
                    
                    if consecutive_empty_pages >= max_consecutive_empty:
                        logger.info(f"\n🛑 连续 {max_consecutive_empty} 页无新数据，自动停止")
                        break
                    
                    await asyncio.sleep(2)
                    continue
                else:
                    consecutive_empty_pages = 0
                
                # 3. 抓取详情并按批次保存
                logger.info(f"\n开始抓取详情...")
                
                valid_jobs = []
                
                for i in range(0, len(new_jobs), batch_size):
                    batch = new_jobs[i:i + batch_size]
                    batch_num = i // batch_size + 1
                    total_batches = (len(new_jobs) + batch_size - 1) // batch_size
                    
                    logger.info(f"\n批次 {batch_num}/{total_batches}: 处理 {len(batch)} 个职位")
                    
                    for j, job in enumerate(batch, 1):
                        try:
                            logger.info(f"  [{j}/{len(batch)}] {job.title[:40]}...")
                            detail = await scraper.fetch_job_detail(job.url)
                            
                            if detail:
                                stats["fetched"] += 1
                                valid_jobs.append(detail)
                                logger.info(f"    ✓ 成功")
                            else:
                                stats["failed"] += 1
                                logger.info(f"    ✗ 失败")
                            
                            await asyncio.sleep(1)
                            
                        except Exception as e:
                            stats["failed"] += 1
                            logger.error(f"    ✗ 错误: {e}")
                    
                    # 保存当前批次
                    if valid_jobs:
                        logger.info(f"\n  💾 保存 {len(valid_jobs)} 个职位到数据库...")
                        saved_count = await scraper.save_jobs_to_db(valid_jobs)
                        stats["saved"] += saved_count
                        logger.info(f"  ✅ 成功保存 {saved_count} 个职位")
                        valid_jobs = []
                
                stats["to_fetch"] += len(new_jobs)
                
                if page < max_pages:
                    await asyncio.sleep(2)
            
            await scraper.close()
            
            # 更新日志（先 ping 防止连接超时断开）
            end_time = datetime.now()
            duration = int((end_time - start_time).total_seconds())
            
            try:
                conn.ping(reconnect=True)
                with conn.cursor() as cursor:
                    cursor.execute(
                        """UPDATE job_scrape_logs 
                           SET status = %s, total_found = %s, new_added = %s, failed = %s,
                               finished_at = %s, duration_seconds = %s
                           WHERE id = %s""",
                        ('completed', stats['total_found'], stats['saved'], stats['failed'],
                         end_time, duration, log_id)
                    )
                    conn.commit()
                    logger.info("✅ 成功更新 scrape log")
            except Exception as e:
                logger.error(f"Failed to update scrape log: {e}")
            
            # 打印统计
            print_header("国聘测试完成")
            print(f"\n📊 职位统计:")
            print(f"  处理页数: {stats['pages_processed']}")
            print(f"  找到职位: {stats['total_found']}")
            print(f"  已存在: {stats['already_exists']}")
            print(f"  需要抓取: {stats['to_fetch']}")
            print(f"\n🔍 抓取统计:")
            print(f"  成功抓取: {stats['fetched']}")
            print(f"  失败: {stats['failed']}")
            print(f"\n💾 保存统计:")
            print(f"  成功保存: {stats['saved']}")
            print(f"\n⏱️  耗时: {duration} 秒 ({duration/60:.1f} 分钟)")
            
            return True
            
        except Exception as e:
            logger.error(f"国聘测试失败: {e}", exc_info=True)
            
            # 更新日志为失败
            try:
                conn.ping(reconnect=True)
                with conn.cursor() as cursor:
                    cursor.execute(
                        """UPDATE job_scrape_logs 
                           SET status = %s, error_message = %s, finished_at = %s
                           WHERE id = %s""",
                        ('failed', str(e), datetime.now(), log_id)
                    )
                    conn.commit()
            except Exception as update_error:
                logger.error(f"Failed to update error log: {update_error}")
            
            return False
            
    except Exception as e:
        logger.error(f"国聘测试出错: {e}", exc_info=True)
        return False
    finally:
        # 清理资源
        if conn:
            try:
                conn.close()
            except:
                pass
        if ssh_tunnel:
            try:
                ssh_tunnel.stop()
                logger.info("SSH tunnel closed")
            except:
                pass


async def test_company_task():
    """测试 4: 公司官网定时任务（与 scheduler.py 中的公司官网爬虫逻辑一致）"""
    print_header("测试公司官网定时任务")
    
    ssh_tunnel = None
    conn = None
    
    # 当前已启用的公司列表（与 scheduler.py 中 ENABLED_COMPANIES 保持一致）
    ENABLED_COMPANIES = [
        "alibaba",   # 阿里巴巴（聚合模式，自动发现子站）
        "tencent",   # 腾讯（Vue SPA，需要专用 TencentScraper）
    ]
    
    try:
        from app.services.scraper.sources.company_configs import get_config_by_id
        import pymysql
        
        # 创建带 SSH 隧道的数据库连接
        logger.info("创建数据库连接（支持 SSH 隧道）...")
        conn, ssh_tunnel = get_db_connection_with_tunnel()
        
        if conn is None:
            logger.error("无法创建数据库连接")
            return False
        
        logger.info(f"开始测试公司官网定时任务...")
        logger.info(f"  - 已启用公司: {', '.join(ENABLED_COMPANIES)}")
        
        start_time = datetime.now()
        company_results = {}
        total_saved = 0
        
        for company_id in ENABLED_COMPANIES:
            log_id = None
            try:
                config = get_config_by_id(company_id)
                if not config:
                    logger.warning(f"[公司官网] 未找到配置: {company_id}，跳过")
                    company_results[company_id] = {"status": "skipped", "error": "config not found"}
                    continue
                
                # 创建爬虫日志
                try:
                    with conn.cursor() as cursor:
                        cursor.execute(
                            """INSERT INTO job_scrape_logs (source, status, started_at)
                               VALUES (%s, %s, %s)""",
                            (company_id, 'running', datetime.now())
                        )
                        conn.commit()
                        log_id = cursor.lastrowid
                        logger.info(f"[公司官网] 创建 scrape log: {log_id} (source={company_id})")
                except Exception as e:
                    logger.error(f"Failed to create scrape log for {company_id}: {e}")
                
                logger.info(f"\n{'─' * 40}")
                logger.info(f"[公司官网] 开始爬取: {config.company_name} ({company_id})")
                logger.info(f"  URL: {config.career_url}")
                logger.info(f"  类型: {config.page_type.value}")
                
                # 根据 config.scraper_class 自动选择专用爬虫或通用爬虫
                scraper = config.create_scraper(headless=True)
                
                # 爬取职位（增量模式：逐页去重+保存，遇到全部重复则停止）
                max_pages = config.pagination.get("max_pages", 10) if config.pagination else 10
                logger.info(f"  最大页数: {max_pages}")
                
                new_jobs = await scraper.fetch_all_jobs(
                    keyword=None,
                    city=None,
                    max_pages=max_pages,
                    fetch_details=False,
                    incremental=True,
                )
                
                stats = scraper.incremental_stats
                saved_count = stats["new_saved"]
                total_saved += saved_count
                
                logger.info(
                    f"[公司官网] {config.company_name}: "
                    f"发现 {stats['total_found']} 个, "
                    f"💾 新增 {saved_count} 个, "
                    f"⏭ 重复 {stats['duplicates']} 个"
                )
                
                company_results[company_id] = {
                    "status": "completed",
                    "company_name": config.company_name,
                    "total_found": stats["total_found"],
                    "saved": saved_count,
                    "duplicates": stats["duplicates"],
                }
                
                # 更新 scrape log（先 ping 防止连接超时断开）
                if log_id:
                    try:
                        conn.ping(reconnect=True)
                        company_end = datetime.now()
                        company_duration = int((company_end - start_time).total_seconds())
                        with conn.cursor() as cursor:
                            cursor.execute(
                                """UPDATE job_scrape_logs 
                                   SET status = %s, total_found = %s, new_added = %s,
                                       finished_at = %s, duration_seconds = %s
                                   WHERE id = %s""",
                                ('completed', stats['total_found'], saved_count,
                                 company_end, company_duration, log_id)
                            )
                            conn.commit()
                    except Exception as e:
                        logger.error(f"Failed to update scrape log: {e}")
                
            except Exception as e:
                logger.error(f"[公司官网] {company_id} 爬取失败: {e}", exc_info=True)
                company_results[company_id] = {
                    "status": "failed",
                    "error": str(e),
                }
                
                # 更新 scrape log 为失败
                if log_id:
                    try:
                        conn.ping(reconnect=True)
                        with conn.cursor() as cursor:
                            cursor.execute(
                                """UPDATE job_scrape_logs 
                                   SET status = %s, error_message = %s, finished_at = %s
                                   WHERE id = %s""",
                                ('failed', str(e), datetime.now(), log_id)
                            )
                            conn.commit()
                    except Exception as update_error:
                        logger.error(f"Failed to update error log: {update_error}")
            
            # 公司之间间隔
            await asyncio.sleep(3)
        
        # 打印汇总
        end_time = datetime.now()
        duration = int((end_time - start_time).total_seconds())
        
        print_header("公司官网测试完成")
        print(f"\n已启用公司: {len(ENABLED_COMPANIES)}")
        for cid, result in company_results.items():
            status = result.get("status", "unknown")
            if status == "completed":
                name = result.get("company_name", cid)
                found = result.get("total_found", 0)
                saved = result.get("saved", 0)
                print(f"  ✅ {name}: 找到 {found}, 新增 {saved}")
            elif status == "skipped":
                print(f"  ⏭️  {cid}: 跳过 ({result.get('error', '')})")
            else:
                print(f"  ❌ {cid}: 失败 ({result.get('error', '')})")
        
        print(f"\n总计新增: {total_saved} 个职位")
        print(f"耗时: {duration} 秒 ({duration/60:.1f} 分钟)")
        
        return True
            
    except Exception as e:
        logger.error(f"公司官网测试出错: {e}", exc_info=True)
        return False
    finally:
        # 清理资源
        if conn:
            try:
                conn.close()
            except:
                pass
        if ssh_tunnel:
            try:
                ssh_tunnel.stop()
                logger.info("SSH tunnel closed")
            except:
                pass


async def test_all_tasks():
    """测试 5: 测试所有定时任务"""
    print_header("测试所有定时任务")
    
    results = {}
    
    # 1. V2EX
    logger.info("\n\n" + "🔹" * 30)
    logger.info("1/4: 测试 V2EX 定时任务")
    logger.info("🔹" * 30)
    results['v2ex'] = await test_v2ex_task()
    
    # 2. 电鸭
    logger.info("\n\n" + "🔹" * 30)
    logger.info("2/4: 测试电鸭定时任务")
    logger.info("🔹" * 30)
    results['eleduck'] = await test_eleduck_task()
    
    # 3. 国聘
    logger.info("\n\n" + "🔹" * 30)
    logger.info("3/4: 测试国聘定时任务")
    logger.info("🔹" * 30)
    results['guopin'] = await test_guopin_task()
    
    # 4. 公司
    logger.info("\n\n" + "🔹" * 30)
    logger.info("4/4: 测试公司定时任务")
    logger.info("🔹" * 30)
    results['company'] = await test_company_task()
    
    # 打印总结
    print_header("所有测试完成")
    print("\n测试结果:")
    print(f"  V2EX:   {'✅ 成功' if results['v2ex'] else '❌ 失败'}")
    print(f"  电鸭:   {'✅ 成功' if results['eleduck'] else '❌ 失败'}")
    print(f"  国聘:   {'✅ 成功' if results['guopin'] else '❌ 失败'}")
    print(f"  公司:   {'✅ 成功' if results['company'] else '❌ 失败'}")
    
    success_count = sum(1 for v in results.values() if v)
    print(f"\n总计: {success_count}/4 成功")
    
    return all(results.values())


def main():
    """主函数"""
    while True:
        try:
            print_menu()
            choice = input("请选择 [0-5]: ").strip()
            
            if choice == "0":
                print("\n退出")
                break
            elif choice == "1":
                confirm = input("\n确认测试 V2EX 定时任务? [y/N]: ").strip().lower()
                if confirm == 'y':
                    asyncio.run(test_v2ex_task())
                else:
                    print("已取消")
            elif choice == "2":
                confirm = input("\n确认测试电鸭定时任务? [y/N]: ").strip().lower()
                if confirm == 'y':
                    asyncio.run(test_eleduck_task())
                else:
                    print("已取消")
            elif choice == "3":
                confirm = input("\n确认测试国聘定时任务? [y/N]: ").strip().lower()
                if confirm == 'y':
                    asyncio.run(test_guopin_task())
                else:
                    print("已取消")
            elif choice == "4":
                confirm = input("\n确认测试公司定时任务? [y/N]: ").strip().lower()
                if confirm == 'y':
                    asyncio.run(test_company_task())
                else:
                    print("已取消")
            elif choice == "5":
                confirm = input("\n确认测试所有定时任务? [y/N]: ").strip().lower()
                if confirm == 'y':
                    asyncio.run(test_all_tasks())
                else:
                    print("已取消")
            else:
                print("无效选择")
            
            print("\n")
            input("按 Enter 继续...")
            
        except KeyboardInterrupt:
            print("\n\n退出")
            break
        except Exception as e:
            logger.error(f"\n❌ 错误: {e}", exc_info=True)
            input("按 Enter 继续...")


if __name__ == "__main__":
    # 如果有命令行参数，直接运行对应测试
    if len(sys.argv) > 1:
        arg = sys.argv[1]
        if arg == "1" or arg == "v2ex":
            asyncio.run(test_v2ex_task())
        elif arg == "2" or arg == "eleduck":
            asyncio.run(test_eleduck_task())
        elif arg == "3" or arg == "guopin":
            asyncio.run(test_guopin_task())
        elif arg == "4" or arg == "company":
            asyncio.run(test_company_task())
        elif arg == "5" or arg == "all":
            asyncio.run(test_all_tasks())
        else:
            print(f"未知参数: {arg}")
            print("可用: 1/v2ex, 2/eleduck, 3/guopin, 4/company, 5/all")
    else:
        main()
