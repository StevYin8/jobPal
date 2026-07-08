# JobPal AI Backend

JobPal 后端服务，基于 Python FastAPI 构建，集成阿里云通义千问 AI 能力。

## 功能特性

### AI 功能
- **简历优化** (`POST /api/ai/resume/optimize`): 优化用户简历内容
- **JD 匹配分析** (`POST /api/ai/jd/match`): 分析简历与职位的匹配度
- **JD 解析** (`POST /api/ai/jd/parse`): 解析职位描述为结构化数据
- **面试信息解析** (`POST /api/ai/interview/parse`): 从面试通知中提取结构化信息

### 爬虫功能
- **职位爬取** (`POST /api/admin/scraper/trigger`): 从 V2EX 等平台爬取职位信息
- **批量写入**: 每爬取 N 条数据立即写入数据库，支持断点续传
- **智能去重**: 自动跳过已存在的职位，避免重复保存
- **详情获取**: 自动获取职位详情页内容（JD）
- **SQL 优化**: 动态构建 INSERT 语句，正确处理空字段

> 📖 详细说明请查看：
> - [批量写入文档](./SCRAPER_BATCH_WRITE.md)
> - [SQL 修复文档](./SQL_INSERT_FIX.md)
> - [改进总结](./SCRAPER_IMPROVEMENTS_SUMMARY.md)

## 技术栈

- **语言**: Python 3.11+
- **Web 框架**: FastAPI
- **数据库**: MySQL 8.0 / PostgreSQL (通过 SQLAlchemy 支持)
- **ORM**: SQLAlchemy + Alembic (数据库迁移)
- **AI 模型**: 阿里云 DashScope (通义千问)

## 快速开始

### 1. 安装依赖

```bash
# 创建虚拟环境
python3 -m venv venv
source venv/bin/activate  # macOS/Linux
# venv\Scripts\activate  # Windows

# 安装依赖
pip install -r requirements.txt
```

### 2. 配置环境变量

```bash
# 复制示例配置
cp .env.example .env

# 编辑 .env 文件，填入实际配置
```

必须配置的环境变量:

| 变量名 | 说明 | 示例 |
|--------|------|------|
| `DB_URL` | 数据库连接字符串 | `mysql+pymysql://user:pass@localhost:3306/jobpal_ai` |
| `DASHSCOPE_API_KEY` | 通义千问 API Key | `sk-xxxxxxxx` |

可选配置:

| 变量名 | 说明 | 默认值 |
|--------|------|--------|
| `AI_MONTHLY_CALL_LIMIT_FREE` | 免费用户每月 AI 调用次数限制 | `15` |
| `AI_MONTHLY_TOKENS_LIMIT_FREE` | 免费用户每月 Token 限制 | `50000` |
| `AI_MODEL_NAME` | 使用的 AI 模型 | `qwen-turbo` |
| `LOG_LEVEL` | 日志级别 | `info` |
| `ALLOW_ORIGINS` | CORS 允许的源 | `*` |

### 3. 初始化数据库

```bash
# 方式一：使用 Alembic 迁移（推荐生产环境）
alembic upgrade head

# 方式二：直接创建表（开发环境）
# 启动应用时会自动创建表
```

### 4. 运行服务

```bash
# 开发模式（支持热重载）
python run.py

# 或使用 uvicorn
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

服务启动后访问:
- API 文档: http://localhost:8000/api/docs
- ReDoc 文档: http://localhost:8000/api/redoc
- 健康检查: http://localhost:8000/api/health

### 5. Scraper Worker 本地运行

```bash
scripts/local/run_mac_scraper_worker.sh
```

默认设计：
- 线上 Web 进程默认不启动定时爬虫（`SCRAPER_RUN_IN_WEB=false`）
- Scraper Worker 迁移到本地 Mac mini 独立运行，直接写入同一个线上数据库
- 本地脚本默认不做启动补跑（`SCRAPER_RUN_ON_START=false`），避免开机或重启时和 OpenClaw 抢资源
- 本地脚本使用 `nice -n 15`、更低 CPU/内存阈值、较短单轮预算和更少页面数
- Worker 每日 `00:00` 会按顺序串行运行：`companies_batch_a`、`companies_batch_b`、`companies_batch_c`、`guopin`。如果已有任何爬虫正在运行，会被全局运行锁跳过，不会并发重入；Eleduck 当前默认 mock，不在每日串行任务中运行
- Worker 仍保留独立分时任务作为补跑窗口：`01:20 companies_batch_a`、`03:20 companies_batch_b`、`04:00 guopin`、`05:20 companies_batch_c`
- Guopin 默认最多扫描 50 页作为安全上限；正常退出条件是遇到空页，或连续 3 页全部为数据库已有职位
- 每个任务带系统负载门禁、单轮预算、熔断与低负载恢复
- 如果进程被 kill，Worker 重启时会清理残留互斥锁，并把超过 `SCRAPER_RUNNING_LOG_STALE_AFTER_MINUTES` 的 `running` 日志标记为 `failed`
- 可选启用外部告警 webhook（`SCRAPER_ALERT_WEBHOOK_URL`），上报连续高 CPU 与 cgroup OOM 计数增长事件

本地 Mac mini 常驻运行：

```bash
mkdir -p ~/Library/LaunchAgents
mkdir -p /Users/stev/Projects/jobPal/JobPal-backend/logs
cp /Users/stev/Projects/jobPal/JobPal-backend/deploy/launchd/com.jobpal.scraper-worker.plist.example ~/Library/LaunchAgents/com.jobpal.scraper-worker.plist
launchctl bootout "gui/$(id -u)" ~/Library/LaunchAgents/com.jobpal.scraper-worker.plist 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" ~/Library/LaunchAgents/com.jobpal.scraper-worker.plist
launchctl enable "gui/$(id -u)/com.jobpal.scraper-worker"
launchctl kickstart -k "gui/$(id -u)/com.jobpal.scraper-worker"
```

查看状态和日志：

```bash
launchctl print "gui/$(id -u)/com.jobpal.scraper-worker"
tail -f /Users/stev/Projects/jobPal/JobPal-backend/logs/jobpal-scraper-launchd.out.log
tail -f /Users/stev/Projects/jobPal/JobPal-backend/logs/jobpal-scraper-worker.log
```

停止本地 worker：

```bash
launchctl bootout "gui/$(id -u)" ~/Library/LaunchAgents/com.jobpal.scraper-worker.plist
```

### 5.1 本地 Scraper 看板

看板是单独的本地服务，不启动线上 Web 后端入口 `app.main`。它只监听 `127.0.0.1`，读取本地 worker lock/state 文件、数据库爬虫日志和本地白名单配置。

```bash
/Users/stev/Projects/jobPal/JobPal-backend/scripts/local/run_scraper_dashboard.sh
```

打开：

```text
http://127.0.0.1:8765/api/admin/scraper/dashboard
```

JSON 状态接口：

```text
http://127.0.0.1:8765/api/admin/scraper/dashboard/status
```

公开职位搜索页不会链接到这个本地看板。线上子域名只应放行 `/`、`/jobs`、`/web-assets/`、`/favicon.ico` 和 `/api/public/jobs`，不要把 `/api/jobs` 或 `/api/admin` 暴露给公网。

### 5.1.1 公开职位搜索页

后端提供独立页面和只读公开 API：

```text
http://127.0.0.1:8000/jobs
http://127.0.0.1:8000/api/public/jobs
```

jobpal.dev 域名 nginx 示例见：

```text
deploy/nginx/jobpal.dev.conf.example
```

生产环境要求 `https://jobpal.dev/` 直接返回首页，不能重定向到 `/jobs`。如果线上出现输入 `jobpal.dev` 后地址栏变成 `https://jobpal.dev/jobs`，通常是 nginx 或 Cloudflare 规则在 FastAPI 前面做了 301/302。先在服务器上检查：

```bash
curl -I https://jobpal.dev/
sudo nginx -T | grep -nE 'server_name jobpal.dev|return 30[12].*/jobs|location = /'
```

`location = /` 应代理到 `http://127.0.0.1:8000/`，不要写 `return 301 /jobs` 或 `return 302 /jobs`。改完后执行：

```bash
sudo nginx -t && sudo systemctl reload nginx
curl -I https://jobpal.dev/
```

期望结果：`https://jobpal.dev/` 返回 `200` 且没有 `Location: .../jobs`。

### 5.2 ECS + Supervisor 自动部署说明（当前生效）

当前仓库已提供：

- `scripts/install_supervisor_worker.sh`
- `.github/workflows/deploy-backend.yml`

当前自动部署链路会在 push 到 `main` 后：

1. GitHub Actions 打包 `JobPal-backend`
2. 上传到 ECS：`/var/www/jobpal-backend`
3. 安装依赖、执行 `alembic upgrade head`
4. 执行 `scripts/install_supervisor_worker.sh`，默认停止并移除远端 `jobpal-worker`
5. 自动执行：

```bash
supervisorctl reread
supervisorctl update
supervisorctl restart jobpal
```

这样服务器上只保留一个常驻进程：

```text
jobpal        -> Web API
```

其中：

- `jobpal` 继续负责 FastAPI Web 服务
- 远端 `jobpal-worker` 默认禁用，避免爬虫占用线上 CPU、内存和 Playwright 资源
- 如果临时需要恢复远端 worker，手动执行 `REMOTE_SCRAPER_WORKER_ENABLED=true scripts/install_supervisor_worker.sh`

默认日志位置：

- Web 日志：`/var/log/jobpal/jobpal.log`

注意：

- 当前线上部署是 **ECS + Supervisor + GitHub Actions**，不是 Railway 双 service
- Web 侧保持：`SCRAPER_RUN_IN_WEB=false`
- Scheduler 由本地 Mac mini 独立承载，避免与线上 Web API 抢资源

### 6. 测试爬虫功能（可选）

```bash
# 测试批量写入爬虫
python test_batch_scraper.py

# 或运行示例
python examples/batch_scraper_example.py
```

## API 使用说明

### 通用请求头

所有 AI 接口需要携带以下 Header:

```
X-User-Id: <用户匿名ID，UUID格式>
X-App-Version: <App版本号，可选>
```

### 统一响应格式

成功响应:
```json
{
  "success": true,
  "data": { ... },
  "error": null
}
```

错误响应:
```json
{
  "success": false,
  "data": null,
  "error": {
    "code": "RATE_LIMIT_EXCEEDED",
    "message": "Daily AI usage limit reached",
    "details": {}
  }
}
```

### 错误码

| 错误码 | 说明 |
|--------|------|
| `MISSING_USER_ID` | 缺少 X-User-Id 请求头 |
| `RATE_LIMIT_EXCEEDED` | 超出每日使用限额 |
| `INVALID_INPUT` | 请求参数无效 |
| `MODEL_ERROR` | AI 模型调用失败 |
| `URL_FETCH_ERROR` | URL 内容获取失败 |
| `INTERNAL_ERROR` | 服务器内部错误 |

## 项目结构

```
JobPal-backend/
├── app/
│   ├── __init__.py
│   ├── main.py              # FastAPI 应用入口
│   ├── config.py            # 配置管理
│   ├── database.py          # 数据库连接
│   ├── models/              # 数据库模型
│   │   ├── user.py          # 用户模型
│   │   └── ai_usage.py      # AI 使用记录模型
│   ├── schemas/             # Pydantic 模型
│   │   ├── common.py        # 通用响应模型
│   │   ├── resume.py        # 简历相关模型
│   │   ├── jd.py            # JD 相关模型
│   │   └── interview.py     # 面试相关模型
│   ├── services/            # 业务服务
│   │   ├── user_service.py  # 用户服务
│   │   ├── rate_limiter.py  # 限流服务
│   │   ├── ai_service.py    # AI 服务
│   │   ├── prompts.py       # AI Prompt 模板
│   │   └── url_fetcher.py   # URL 内容获取
│   └── api/                 # API 路由
│       ├── dependencies.py  # 依赖注入
│       └── routes/          # 路由定义
│           ├── health.py
│           ├── resume.py
│           ├── jd.py
│           └── interview.py
├── alembic/                 # 数据库迁移
│   ├── env.py
│   └── versions/
├── alembic.ini
├── requirements.txt
├── .env.example
├── run.py
└── README.md
```

## 生产部署

### 使用 Gunicorn + Uvicorn

```bash
gunicorn app.main:app -w 4 -k uvicorn.workers.UvicornWorker -b 0.0.0.0:8000
```

### Nginx 反向代理配置

```nginx
server {
    listen 80;
    server_name your-domain.com;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

### Docker 部署

```dockerfile
FROM python:3.11-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

## 获取通义千问 API Key

1. 访问 [阿里云 DashScope 控制台](https://dashscope.console.aliyun.com/)
2. 开通 DashScope 服务
3. 创建 API Key
4. 将 API Key 配置到 `.env` 文件中

## License

MIT
