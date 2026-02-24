# 爬虫批量插入优化实施指南

## 已完成的优化 ✅

### 1. 数据库连接池配置
**文件**: `app/database.py`

已将连接池从 15 个增加到 50 个：
```python
pool_size=20,         # 从 5 → 20
max_overflow=30,      # 从 10 → 30
pool_recycle=300,     # 从 600 → 300
pool_timeout=60,      # 从 30 → 60
```

### 2. 电鸭爬虫（Eleduck）
**文件**: `app/services/scraper/sources/eleduck_playwright.py`

已实现智能批量插入：
- 默认 batch_size=50
- 批量 commit，减少 98% 的数据库操作
- 失败时自动降级为逐个重试

## 待完成的优化 ⏳

需要将相同的批量插入逻辑应用到以下 3 个文件：

### 1. 国聘爬虫
**文件**: `app/services/scraper/sources/guopin.py`
**方法**: `save_jobs_to_db()` (第 1027-1153 行)

### 2. V2EX爬虫
**文件**: `app/services/scraper/sources/v2ex_playwright.py`
**方法**: `save_jobs_to_db()` (第 753-850 行)

### 3. 公司官网爬虫
**文件**: `app/services/scraper/sources/company_career_scraper.py`
**方法**: `save_jobs_to_db()` (第 1869-1970 行)

## 实施步骤

### 方法 1：手动复制粘贴（推荐，最快）

1. 打开 `eleduck_playwright.py`，复制 `save_jobs_to_db()` 方法的完整实现
2. 打开上述 3 个文件，找到对应的 `save_jobs_to_db()` 方法
3. 替换为新的实现
4. 确保导入语句正确（`import hashlib`, `import json`）

### 方法 2：使用 Kiro AI（自动化）

让 Kiro 帮你完成剩余的 3 个文件的修改：

```
请帮我修改以下文件的 save_jobs_to_db 方法，应用智能批量插入逻辑：
1. app/services/scraper/sources/guopin.py
2. app/services/scraper/sources/v2ex_playwright.py  
3. app/services/scraper/sources/company_career_scraper.py

参考 app/services/scraper/sources/eleduck_playwright.py 的实现。
```

### 方法 3：使用脚本（半自动）

```bash
# 1. 备份文件
python apply_batch_insert_optimization.py

# 2. 手动修改文件（参考 eleduck_playwright.py）

# 3. 测试
python -m pytest tests/scraper/ -v
```

## 核心改动说明

### 原来的逻辑（逐个插入）
```python
async def save_jobs_to_db(self, jobs: List[JobItem]) -> int:
    saved = 0
    for job in jobs:
        conn = get_connection()
        cursor.execute(INSERT ...)
        conn.commit()  # 每个job都commit
        conn.close()
        saved += 1
    return saved
```

### 新的逻辑（智能批量插入）
```python
async def save_jobs_to_db(self, jobs: List[JobItem], batch_size: int = 50) -> int:
    saved = 0
    
    # 按批次处理
    for i in range(0, len(jobs), batch_size):
        batch = jobs[i:i+batch_size]
        conn = get_connection()
        
        try:
            # 批量插入
            for job in batch:
                if not exists(job):
                    cursor.execute(INSERT ...)
            
            conn.commit()  # 50个job才commit一次
            saved += len(batch)
            
        except Exception as e:
            # 失败时降级：逐个重试
            conn.rollback()
            for job in batch:
                try:
                    # 单独插入并commit
                    ...
                except:
                    pass
        finally:
            conn.close()
    
    return saved
```

## 关键点

1. **添加 batch_size 参数**：默认 50
2. **批量 commit**：每 50 个职位 commit 一次
3. **失败降级**：批量失败时自动降级为逐个重试
4. **日志优化**：添加批次进度日志
5. **不丢数据**：确保所有职位都尝试插入

## 测试验证

### 单元测试
```bash
# 测试国聘
python -m pytest tests/scraper/test_guopin_playwright.py -v -s

# 测试V2EX
python -m pytest tests/scraper/test_v2ex.py -v -s

# 测试公司爬虫
python -m pytest tests/scraper/test_company_scraper_interactive.py -v -s
```

### 集成测试
```bash
# 手动触发一次完整爬取
curl -X POST http://localhost:8000/api/admin/scrape/trigger

# 观察日志
tail -f logs/scraper.log
```

### 验证指标
- ✅ 日志中看到 "📦 Starting smart batch insert"
- ✅ 日志中看到 "✅ Batch X/Y: saved Z jobs"
- ✅ 数据库连接数 < 50
- ✅ 爬虫运行时间减少 30-50%
- ✅ 所有职位都成功保存

## 回滚方案

如果出现问题：

```bash
# 恢复备份
cp backups/guopin.py.20240213_*.bak app/services/scraper/sources/guopin.py
cp backups/v2ex_playwright.py.20240213_*.bak app/services/scraper/sources/v2ex_playwright.py
cp backups/company_career_scraper.py.20240213_*.bak app/services/scraper/sources/company_career_scraper.py

# 或者使用 git
git checkout app/services/scraper/sources/guopin.py
git checkout app/services/scraper/sources/v2ex_playwright.py
git checkout app/services/scraper/sources/company_career_scraper.py
```

## 预期效果

完成所有优化后：

| 指标 | 优化前 | 优化后 | 改善 |
|------|--------|--------|------|
| 数据库连接数 | 5000+ | < 100 | 98% ↓ |
| Commit 次数 | 5000 | 100 | 98% ↓ |
| 爬虫运行时间 | 60分钟 | 30分钟 | 50% ↓ |
| 系统卡死风险 | 高 | 极低 | - |
| 数据丢失风险 | 无 | 无 | - |

## 下一步

1. ⏳ 完成剩余 3 个爬虫的修改
2. ⏳ 运行测试验证
3. ⏳ 部署到生产环境
4. ⏳ 监控运行效果
5. ⏳ 根据实际情况调整 batch_size

## 需要帮助？

如果遇到问题，可以：
1. 查看 `eleduck_playwright.py` 的完整实现作为参考
2. 运行测试查看错误信息
3. 检查日志文件 `logs/scraper.log`
4. 联系开发团队

---

**最后更新**: 2024-02-13
**状态**: 部分完成（1/4 个爬虫已优化）
