# 电鸭爬虫连接问题修复

## 问题描述
运行电鸭定时任务时出现错误:
```
(pymysql.err.OperationalError) (2013, 'Lost connection to MySQL server during query')
```

## 根本原因
长时间运行的爬虫任务导致 MySQL 连接超时断开。

## 已实施的修复

### 1. 优化数据库连接池配置 (`app/database.py`)
- ✅ 增加连接池大小: `pool_size=5` (原来是 3)
- ✅ 增加溢出连接: `max_overflow=10` (原来是 5)
- ✅ 缩短连接回收时间: `pool_recycle=600` (10分钟，原来是30分钟)
- ✅ 增加读写超时: `read_timeout=300`, `write_timeout=300` (5分钟，原来是1分钟)

### 2. 改进爬虫数据库连接 (`eleduck_playwright.py`)
- ✅ 使用直接的 pymysql 连接（绕过连接池）
- ✅ 增加连接超时: `connect_timeout=30`
- ✅ 增加读写超时: `read_timeout=300`, `write_timeout=300`
- ✅ 添加 SSH 隧道失败时的降级处理

### 3. 禁用 SSH 隧道（默认）
- ✅ 更新 `.env`: `USE_SSH_TUNNEL=false`
- ✅ 更新 `config.py`: 默认值改为 `False`
- ✅ 添加详细的配置说明

### 4. 改进测试脚本 (`test_scheduled_tasks.py`)
- ✅ 添加 SSH 隧道检查
- ✅ 添加更好的错误处理
- ✅ 确保数据库 session 正确关闭

### 5. 新增工具和文档
- ✅ `check_dependencies.py`: 检查依赖是否安装
- ✅ `DATABASE_CONNECTION_TROUBLESHOOTING.md`: 详细的故障排查指南

## 如何测试修复

### 方法 1: 直接运行测试（推荐）
```bash
cd JobPal-backend
python tests/scraper/test_scheduled_tasks.py 2
```

### 方法 2: 使用交互式菜单
```bash
cd JobPal-backend
python tests/scraper/test_scheduled_tasks.py
# 然后选择 2 (测试电鸭定时任务)
```

## 如果还是失败

### 检查 1: 网络连接
```bash
# 测试是否能连接到 RDS
telnet rm-bp1dk0emp38whi3z39o.mysql.rds.aliyuncs.com 3306
```

如果连接失败，你需要:
1. 检查 RDS 白名单是否包含你的 IP
2. 或者启用 SSH 隧道

### 检查 2: 启用 SSH 隧道（如果需要）

如果你的网络无法直接访问 RDS，需要通过跳板机:

1. 安装 sshtunnel:
```bash
pip install sshtunnel
```

2. 编辑 `.env`:
```bash
USE_SSH_TUNNEL=true
```

3. 重新运行测试

### 检查 3: 依赖检查
```bash
python check_dependencies.py
```

应该看到:
```
✅ sshtunnel: 已安装 (如果启用了 SSH 隧道)
✅ playwright: 已安装
✅ pymysql: 已安装
```

## 配置说明

### 直接连接（推荐，如果网络允许）
```bash
# .env
USE_SSH_TUNNEL=false
```

优点:
- 更快
- 更稳定
- 不需要额外依赖

### SSH 隧道连接（网络受限时使用）
```bash
# .env
USE_SSH_TUNNEL=true
SSH_HOST=120.55.96.42
SSH_PORT=22
SSH_USER=root
SSH_PKEY=/Users/stev/.ssh/github_actions_deploy
SSH_PASSPHRASE=Stev970425@
```

优点:
- 可以绕过网络限制
- 通过跳板机访问 RDS

缺点:
- 需要安装 sshtunnel
- 稍慢一些
- 需要维护 SSH 密钥

## 技术细节

### 为什么会超时？
1. 爬虫任务运行时间长（几分钟到几十分钟）
2. SQLAlchemy 连接池的连接可能在任务中途被回收
3. MySQL 服务器有 `wait_timeout` 限制（默认 8 小时，但可能被配置为更短）

### 如何解决？
1. **使用直接连接**: 爬虫使用 pymysql 直接连接，不经过连接池
2. **增加超时**: 读写超时从 60 秒增加到 300 秒（5分钟）
3. **批量保存**: 每解析 10 个职位就保存一次，避免长时间持有连接
4. **连接测试**: 使用 `pool_pre_ping=True` 在使用前测试连接

## 相关文件

- `app/database.py`: 数据库连接配置
- `app/config.py`: 应用配置
- `app/services/scraper/sources/eleduck_playwright.py`: 电鸭爬虫
- `tests/scraper/test_scheduled_tasks.py`: 测试脚本
- `.env`: 环境变量配置
- `DATABASE_CONNECTION_TROUBLESHOOTING.md`: 详细故障排查指南

## 预期结果

运行测试后应该看到:
```
============================================================
测试电鸭定时任务
============================================================
2026-01-30 10:24:14.776 | DEBUG    | ... - Registered scraper: eleduck -> EleduckScraper
开始测试电鸭定时任务...
  - 滚动次数: 3
  - 深度解析: 是
  - 检查重复: 是

第 1/3 次滚动
Found 20 posts on page 1
🔍 Pre-check: 5/20 URLs already in DB, will skip
📋 After dedup: 15 posts to process, 5 skipped
...
💾 Batch save: 10/10 jobs saved (total: 10)
...
============================================================
电鸭测试完成
============================================================
找到职位: 15
保存职位: 15
失败: 0
耗时: 45 秒
```

## 总结

所有修复已完成，现在可以运行测试了。如果还有问题，请查看 `DATABASE_CONNECTION_TROUBLESHOOTING.md` 获取更详细的故障排查步骤。
