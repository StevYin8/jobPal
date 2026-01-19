# 如何测试 JD 解析器改进

## 重要说明

**爬虫保存数据时不会调用 JD 解析！**

爬虫流程：
1. 爬取职位列表
2. 获取职位详情（包括完整的 description）
3. **直接保存到数据库**（不解析 JD）

JD 解析流程：
1. 从数据库读取已保存的职位
2. 调用 `jd_parser.parse_jd()` 解析 description
3. 更新数据库中的结构化字段

## 测试方法

### 方法1: 使用测试脚本（推荐）

```bash
cd JobPal-backend

# 步骤1: 应用数据库迁移
./apply_migration.sh

# 步骤2: 测试改进的解析器
python3 test_improved_jd_parser.py

# 步骤3: 如果需要，先爬取一些数据
python3 -m tests.test_scraper 8
# 输入爬取页数，比如 2

# 步骤4: 批量解析已爬取的数据
python3 -m tests.test_scraper 11
# 或者
python3 -m tests.test_scraper 14
```

### 方法2: 使用批量解析脚本

```bash
cd JobPal-backend

# 步骤1: 应用数据库迁移
./apply_migration.sh

# 步骤2: 演练模式（不写入数据库）
python3 scripts/batch_parse_existing_jds.py --limit 10 --dry-run

# 步骤3: 实际执行（写入数据库）
python3 scripts/batch_parse_existing_jds.py --limit 100

# 步骤4: 处理所有记录
python3 scripts/batch_parse_existing_jds.py --all
```

## 测试流程详解

### 完整测试流程

```bash
# 1. 应用数据库迁移（添加 company_address 字段）
cd JobPal-backend
./apply_migration.sh

# 2. 测试解析器（使用示例数据）
python3 test_improved_jd_parser.py

# 3. 如果数据库中没有数据，先爬取一些
python3 -m tests.test_scraper 8
# 输入: 2  （爬取2页）

# 4. 批量解析已爬取的数据（演练模式）
python3 scripts/batch_parse_existing_jds.py --limit 10 --dry-run

# 5. 确认无误后，实际执行
python3 scripts/batch_parse_existing_jds.py --limit 100

# 6. 检查结果
python3 -m tests.test_scraper 4  # 查询数据库
```

## 各个测试的作用

| 测试 | 命令 | 作用 | 是否调用 JD 解析 |
|------|------|------|------------------|
| 测试8 | `python3 -m tests.test_scraper 8` | 爬取并保存数据 | ❌ 否 |
| 测试9 | `python3 -m tests.test_scraper 9` | 测试 JD 解析器（示例数据） | ✅ 是 |
| 测试10 | `python3 -m tests.test_scraper 10` | 测试 JD 解析器（真实数据） | ✅ 是 |
| 测试11 | `python3 -m tests.test_scraper 11` | 批量解析数据库中的 JD | ✅ 是 |
| 测试14 | `python3 -m tests.test_scraper 14` | 重新解析 V2EX 数据 | ✅ 是 |

## 验证改进效果

### 1. 验证 description 完整性

```bash
# 查询数据库，检查 description 是否完整
python3 -c "
from app.database import SessionLocal
from app.models.job import Job

db = SessionLocal()
job = db.query(Job).filter(Job.description.isnot(None)).first()

print(f'Description 长度: {len(job.description)}')
print(f'Company Intro 长度: {len(job.company_intro or \"\")}')
print(f'Job Requirements 长度: {len(job.job_requirements or \"\")}')
print(f'Job Responsibilities 长度: {len(job.job_responsibilities or \"\")}')

# 验证 description 是否包含所有信息
print(f'\\nDescription 包含联系方式: {bool(job.contact_email and job.contact_email in job.description)}')
print(f'Description 包含地址: {bool(job.company_address and job.company_address in job.description)}')
print(f'Description 包含福利: {bool(job.benefits and any(kw in job.description for kw in [\"五险一金\", \"年终奖\"]))}')

db.close()
"
```

### 2. 验证联系方式提取

```bash
# 查询提取的联系方式
python3 -c "
from app.database import SessionLocal
from app.models.job import Job

db = SessionLocal()
jobs = db.query(Job).filter(
    (Job.contact_email.isnot(None)) | 
    (Job.contact_phone.isnot(None)) | 
    (Job.contact_wechat.isnot(None))
).limit(10).all()

print(f'找到 {len(jobs)} 条有联系方式的记录:\\n')
for job in jobs:
    print(f'ID: {job.id}')
    print(f'  邮箱: {job.contact_email}')
    print(f'  电话: {job.contact_phone}')
    print(f'  微信: {job.contact_wechat}')
    print()

db.close()
"
```

### 3. 验证公司简介清理

```bash
# 检查公司简介是否已移除联系方式和福利
python3 -c "
from app.database import SessionLocal
from app.models.job import Job

db = SessionLocal()
jobs = db.query(Job).filter(
    Job.company_intro.isnot(None),
    Job.contact_email.isnot(None)
).limit(5).all()

for job in jobs:
    has_email = job.contact_email in (job.company_intro or '')
    has_benefits = any(kw in (job.company_intro or '') for kw in ['五险一金', '年终奖', '股票期权'])
    
    print(f'ID: {job.id}')
    print(f'  邮箱: {job.contact_email}')
    print(f'  Company Intro 包含邮箱: {has_email}')
    print(f'  Company Intro 包含福利: {has_benefits}')
    print()

db.close()
"
```

## 常见问题

### Q1: 为什么测试8不会调用 JD 解析？

**A**: 爬虫的职责是获取数据，JD 解析是独立的后处理步骤。这样设计的好处：
- 爬虫更快，不会因为 AI 调用而变慢
- 可以随时重新解析，不需要重新爬取
- 解析失败不影响数据保存

### Q2: 如何知道哪些记录已经解析过？

**A**: 检查 `company_intro`, `job_requirements`, `job_responsibilities` 字段是否为空。

```bash
python3 -c "
from app.database import SessionLocal
from app.models.job import Job

db = SessionLocal()

total = db.query(Job).count()
parsed = db.query(Job).filter(
    Job.company_intro.isnot(None),
    Job.job_requirements.isnot(None),
    Job.job_responsibilities.isnot(None)
).count()

print(f'总记录数: {total}')
print(f'已解析: {parsed}')
print(f'未解析: {total - parsed}')

db.close()
"
```

### Q3: 如何重新解析已解析的记录？

**A**: 使用 `--include-parsed` 参数：

```bash
python3 scripts/batch_parse_existing_jds.py --limit 10 --include-parsed
```

## 性能优化建议

1. **分批处理**：不要一次处理所有记录，使用 `--limit` 参数
2. **先演练**：使用 `--dry-run` 验证逻辑
3. **监控 token**：AI 解析会消耗 token，注意成本
4. **手动拆分优先**：改进后的解析器会优先使用正则表达式，节省 60-70% 的 AI 调用

## 总结

✅ **正确的测试流程**：
1. 应用数据库迁移
2. 测试解析器（示例数据）
3. 爬取数据（测试8）
4. 批量解析（测试11或脚本）
5. 验证结果

❌ **错误的理解**：
- ~~测试8会调用 JD 解析~~ → 不会！
- ~~爬虫会自动解析 JD~~ → 不会！
- ~~description 会被修改~~ → 不会！保持完整！
