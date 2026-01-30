# 修复定时任务测试的 SSH 隧道问题

## 问题描述

运行 `tests/scraper/test_scheduled_tasks.py` 测试国聘定时任务时，出现以下错误：

```
(pymysql.err.OperationalError) (2013, 'Lost connection to MySQL server during query')
```

## 根本原因

测试脚本中的不同任务使用了不同的数据库连接方式：

1. **电鸭测试** ✅ - 使用 `get_db_connection_with_tunnel()` 函数，支持 SSH 隧道
2. **国聘测试** ❌ - 使用 `SessionLocal()` 直接连接，不支持 SSH 隧道
3. **V2EX 测试** ❌ - 使用 `SessionLocal()` 直接连接，不支持 SSH 隧道
4. **公司测试** ❌ - 使用 `SessionLocal()` 直接连接，不支持 SSH 隧道

由于本地开发环境无法直接访问阿里云 RDS，必须通过 SSH 隧道连接。

## 解决方案

### 1. 统一使用 SSH 隧道连接

修改所有测试函数，统一使用 `get_db_connection_with_tunnel()` 函数：

```python
async def test_xxx_task():
    """测试任务"""
    ssh_tunnel = None
    conn = None
    
    try:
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
                    ('xxx', 'running', datetime.now())
                )
                conn.commit()
                log_id = cursor.lastrowid
        except Exception as e:
            logger.error(f"Failed to create scrape log: {e}")
            raise
        
        # ... 执行任务 ...
        
        # 更新日志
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
        except Exception as e:
            logger.error(f"Failed to update scrape log: {e}")
        
        return True
        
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
```

### 2. 修改的文件

- `JobPal-backend/tests/scraper/test_scheduled_tasks.py`
  - ✅ `test_v2ex_task()` - 已修改为使用 SSH 隧道
  - ✅ `test_eleduck_task()` - 已经使用 SSH 隧道
  - ✅ `test_guopin_task()` - 已修改为使用 SSH 隧道
  - ✅ `test_company_task()` - 已修改为使用 SSH 隧道

### 3. SSH 隧道配置

确保环境变量正确配置（在脚本开头已设置）：

```python
os.environ.setdefault('USE_SSH_TUNNEL', 'true')
os.environ.setdefault('SSH_HOST', '120.55.96.42')
os.environ.setdefault('SSH_PORT', '22')
os.environ.setdefault('SSH_USER', 'root')
os.environ.setdefault('SSH_PKEY', '/Users/stev/.ssh/github_actions_deploy')
os.environ.setdefault('SSH_PASSPHRASE', 'Stev970425@')
```

## 测试验证

运行测试：

```bash
cd JobPal-backend
python tests/scraper/test_scheduled_tasks.py
```

选择选项 3 测试国聘定时任务，应该能够正常连接数据库。

## 技术细节

### SSH 隧道工作原理

1. 通过 SSH 连接到跳板机（120.55.96.42）
2. 在本地创建一个端口转发（127.0.0.1:随机端口）
3. 所有数据库请求通过这个本地端口转发到 RDS
4. 避免了直接暴露 RDS 到公网

### 连接池配置

`get_db_connection_with_tunnel()` 使用 PyMySQL 直接连接，配置了合理的超时：

```python
conn = pymysql.connect(
    host=connect_host,
    port=connect_port,
    user=user,
    password=password,
    database=database,
    charset='utf8mb4',
    connect_timeout=30,      # 连接超时 30 秒
    read_timeout=300,        # 读取超时 5 分钟
    write_timeout=300,       # 写入超时 5 分钟
    autocommit=False
)
```

### 资源清理

使用 `finally` 块确保资源正确清理：

```python
finally:
    if conn:
        try:
            conn.close()
        except:
            pass
    if ssh_tunnel:
        try:
            ssh_tunnel.stop()
        except:
            pass
```

## 相关文件

- `JobPal-backend/tests/scraper/test_scheduled_tasks.py` - 测试脚本
- `JobPal-backend/app/config.py` - SSH 隧道配置
- `JobPal-backend/app/database.py` - 数据库连接配置

## 注意事项

1. **生产环境**：生产环境（Railway）可以直接访问 RDS，不需要 SSH 隧道
2. **本地开发**：本地开发必须使用 SSH 隧道
3. **SSH 密钥**：确保 SSH 私钥文件存在且权限正确（600）
4. **依赖包**：需要安装 `sshtunnel` 包：`pip install sshtunnel`

## 修复时间

2026-01-30 16:30
