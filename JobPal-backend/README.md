# JobPal Backend

JobPal 后端服务，基于 FastAPI，为 iOS 与 Harmony 客户端提供认证、AI 求职能力、职位聚合、收藏、数据同步与会员支付能力。

## 功能概览

### 1. 认证与用户体系
- 手机号验证码登录/注册：`/api/auth/send-code`、`/api/auth/login`
- 手机号密码登录/注册：`/api/auth/phone-login`、`/api/auth/phone-register`
- Apple 登录：`/api/auth/apple-login`
- 华为账号登录：`/api/auth/huawei-login`
- 用户资料与求职意向（Token 模式）：`/api/auth/user/profile`、`/api/auth/user/job-intention`
- 密码修改、手机号更换：`/api/auth/change-password`、`/api/auth/update-phone`

### 2. AI 求职能力
- 简历优化（Pro）：`/api/ai/resume/optimize`
- JD 解析（Pro）：`/api/ai/jd/parse`
- JD 匹配（Pro）：`/api/ai/jd/match`（支持 `full / url / infer` 模式）
- 面试通知解析（Pro）：`/api/ai/interview/parse`
- AI 配额查询：`/api/ai/quota`

### 3. AI 聊天助手
- 流式聊天（SSE）：`/api/ai/chat`
- 同步聊天（非 SSE 回退）：`/api/ai/chat/sync`
- 聊天额度查询：`/api/ai/chat/usage`
- 支持 8 种人格参数（客户端传入 `persona` + `persona_prompt`）
- 支持自动识别并抓取职位链接内容，辅助“添加职位”场景

### 4. 流式 AI 接口（SSE）
- `/api/ai/stream/resume/optimize`
- `/api/ai/stream/jd/match`
- `/api/ai/stream/jd/parse`
- `/api/ai/stream/interview/parse`

### 5. OCR 能力
- 图片文字提取：`/api/ocr/extract`
- 提供多提供商降级链路（OpenAI Vision / 百度 OCR）

### 6. 职位聚合与探索
- 职位列表（智能排序）：`/api/jobs`
- 职位详情：`/api/jobs/{job_id}`
- 统计、城市、来源：`/api/jobs/stats`、`/api/jobs/cities`、`/api/jobs/sources`
- 申请点击追踪：`/api/jobs/{job_id}/apply-click`
- 爬虫日志与调度状态：`/api/jobs/scrape-logs`、`/api/jobs/scheduler/status`

### 7. 收藏职位
- 收藏/取消收藏：`/api/saved-jobs/save`、`/api/saved-jobs/unsave`
- 收藏列表/ID 列表：`/api/saved-jobs/list`、`/api/saved-jobs/ids`

### 8. 职业档案
- 职业档案读取与更新：`/api/career-profile`
- 技能/教育/经历/项目增删改：`/api/career-profile/*`

### 9. 云同步（Pro）
- 上传：`/api/sync/upload`
- 下载：`/api/sync/download`
- 元数据：`/api/sync/metadata`
- 清空云端：`/api/sync/clear`

### 10. 支付与会员
- 通用支付商品与订单：`/api/payment/products`、`/api/payment/create-order`
- Apple 购买同步/恢复：`/api/payment/apple/sync-purchase`、`/api/payment/apple/restore-purchases`
- 华为 IAP 同步/恢复：`/api/payment/huawei/sync-purchase`、`/api/payment/huawei/restore-purchases`
- 标准 Pro 状态查询：`/api/payment/user/pro-status`

### 11. 管理接口
- 同步触发爬虫：`/api/admin/scraper/trigger`
- 爬虫连通性测试：`/api/admin/scraper/test`

## 技术栈

- Python 3.11+
- FastAPI + Uvicorn
- SQLAlchemy + Alembic
- MySQL / PostgreSQL
- DashScope（通义千问）
- APScheduler（爬虫定时任务）
- Loguru（结构化日志）

## 项目结构

```text
JobPal-backend/
├── app/
│   ├── api/routes/          # 所有 API 路由
│   ├── models/              # users/jobs/sync/payment 等模型
│   ├── schemas/             # 请求与响应模型
│   ├── services/            # AI、限流、爬虫、短信、排序等服务
│   ├── middleware/          # 请求链路中间件
│   └── main.py              # 应用入口
├── alembic/                 # 数据库迁移
├── requirements.txt
├── .env.example
└── run.py
```

## 快速开始

### 1. 安装依赖

```bash
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

### 2. 配置环境变量

```bash
cp .env.example .env
```

建议至少配置：
- `DB_URL`
- `DASHSCOPE_API_KEY`
- `SECRET_KEY`

常见可选项：
- `USE_SSH_TUNNEL`、`SSH_*`（本地连远端 DB）
- `ALIYUN_*`（短信验证码）
- `OPENOBSERVE_*`（日志追踪）
- `CAPSOLVER_API_KEY`（爬虫验证）
- `PAYMENT_CALLBACK_URL`
- `SCRAPER_*`（爬虫调度）

### 3. 初始化数据库

```bash
alembic upgrade head
```

### 4. 启动服务

```bash
python run.py
# 或
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

### 5. 访问文档

- Swagger: `http://localhost:8000/api/docs`
- ReDoc: `http://localhost:8000/api/redoc`
- 健康检查: `http://localhost:8000/api/health`

## 鉴权与请求头

### 通用策略
- 优先使用：`Authorization: Bearer <token>`
- 回退使用：`X-User-Id: <device_uuid>`（匿名态）

### 常用头

```text
Authorization: Bearer <token>   # 登录后
X-User-Id: <uuid>               # 匿名态或兼容模式
X-App-Version: <version>
Content-Type: application/json
```

### 说明
- `saved-jobs`、`sync`、`auth/user/*` 等接口要求 Bearer Token。
- 多数 AI 接口支持 Token 优先、`X-User-Id` 回退。
- 简历优化/JD 解析/JD 匹配/面试解析为 Pro 功能。

## 运行与部署建议

### 生产运行

```bash
gunicorn app.main:app -w 4 -k uvicorn.workers.UvicornWorker -b 0.0.0.0:8000
```

### 反向代理
建议通过 Nginx/网关暴露 `/api/*`，并开启 HTTPS。

### 迁移策略
- 开发环境可自动建表。
- 生产环境统一使用 Alembic 迁移。

## 备注

- 当前代码包含 iOS 与 Harmony 的支付/登录/同步适配逻辑，建议保持后端接口稳定，避免多端兼容回归。
- 如需切换 AI 模型、调整风控阈值，可在配置中修改 `AI_MODEL_*` 与相关限流参数。
