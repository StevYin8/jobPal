# 电鸭爬虫完整实现方案

## 架构设计

### 与 V2EX 保持一致

```
首次运行（一次性）:
  ├─ Playwright 滚动加载
  ├─ 获取 3 个月历史数据（~900 条帖子）
  └─ 保存到数据库

日常运行（每天凌晨 1 点）:
  ├─ Feed API 获取最新 25 条
  ├─ 去重检查（通过 source_id）
  └─ 增量保存到数据库
```

## 实现步骤

### 1. 修改 eleduck.py 爬虫

- 保留 Feed API 实现（日常增量更新）
- 添加 `fetch_job_list_history()` 方法（首次获取历史）
- 添加 `fetch_job_detail()` 方法（获取详情）

### 2. 创建定时任务

- `scrape_eleduck_init.py` - 首次运行（获取历史数据）
- `scrape_eleduck_daily.py` - 日常运行（增量更新）
- 配置 crontab 每天凌晨 1 点执行

### 3. 数据库集成

- 使用 `source_id` 作为唯一标识
- 通过 `source_id` 去重
- 记录 `last_fetch_time` 用于增量更新

## 文件清单

```
app/services/scraper/sources/
├── eleduck.py                    # 主爬虫（Feed API + Playwright）
└── eleduck_playwright.py         # 可删除（功能已合并）

scripts/
├── scrape_eleduck_init.py        # 首次运行脚本
└── scrape_eleduck_daily.py       # 日常运行脚本

cron/
└── eleduck_cron.sh               # Crontab 配置
```

## 预期效果

- **首次运行**: 获取 ~900 条帖子（~360 个招聘）
- **日常运行**: 每天新增 2-4 个招聘
- **3 个月后**: 累计 ~43,000 个招聘信息
- **维护成本**: 极低（自动化）
