# 修复数据库缺少联系方式字段问题

## 问题描述

API 请求 `/api/jobs/475` 时报错：
```
OperationalError: (pymysql.err.OperationalError) (1054, "Unknown column 'jobs.application_url' in 'field list'")
```

**原因**：数据库 `jobs` 表缺少联系方式相关字段。

## 缺少的字段

以下字段需要添加到 `jobs` 表：

### 联系方式字段
- `contact_email` - 联系邮箱
- `contact_phone` - 联系电话
- `contact_wechat` - 微信号
- `application_url` - 官方投递链接
- `company_address` - 公司地址

### 结构化 JD 字段
- `company_intro` - 公司简介
- `job_requirements` - 任职要求
- `job_responsibilities` - 岗位职责

## 解决方案（3 种方式）

### 方案 1：使用 Python 脚本（推荐）

最简单快速的方式：

```bash
cd JobPal-backend
python add_contact_fields_direct.py
```

这个脚本会：
- 检查 jobs 表是否存在
- 检查哪些字段已存在
- 只添加缺失的字段
- 显示最终的表结构

### 方案 2：使用 Alembic 迁移

标准的数据库迁移方式：

```bash
cd JobPal-backend
./run_migration.sh
```

或手动执行：

```bash
cd JobPal-backend
alembic upgrade head
```

### 方案 3：直接执行 SQL

如果你更喜欢直接操作数据库：

```bash
cd JobPal-backend
mysql -u root -p jobpal < add_contact_fields.sql
```

或者手动执行 SQL：

```sql
USE jobpal;

ALTER TABLE jobs ADD COLUMN contact_email VARCHAR(255) NULL COMMENT '联系邮箱';
ALTER TABLE jobs ADD COLUMN contact_phone VARCHAR(50) NULL COMMENT '联系电话';
ALTER TABLE jobs ADD COLUMN contact_wechat VARCHAR(100) NULL COMMENT '微信号';
ALTER TABLE jobs ADD COLUMN application_url VARCHAR(1024) NULL COMMENT '官方投递链接';
ALTER TABLE jobs ADD COLUMN company_address VARCHAR(500) NULL COMMENT '公司地址';
ALTER TABLE jobs ADD COLUMN company_intro TEXT NULL COMMENT '公司简介';
ALTER TABLE jobs ADD COLUMN job_requirements TEXT NULL COMMENT '任职要求';
ALTER TABLE jobs ADD COLUMN job_responsibilities TEXT NULL COMMENT '岗位职责';
```

## 验证修复

### 1. 检查字段是否添加成功

```bash
cd JobPal-backend
python -c "
from sqlalchemy import create_engine, text
from app.config import settings
engine = create_engine(settings.DATABASE_URL)
with engine.connect() as conn:
    result = conn.execute(text('''
        SELECT COLUMN_NAME 
        FROM information_schema.columns 
        WHERE table_schema = DATABASE() 
        AND table_name = \"jobs\"
        AND COLUMN_NAME IN (
            \"contact_email\", \"contact_phone\", \"contact_wechat\",
            \"application_url\", \"company_address\",
            \"company_intro\", \"job_requirements\", \"job_responsibilities\"
        )
    '''))
    fields = [row[0] for row in result]
    print(f'找到 {len(fields)} 个联系方式字段:')
    for field in fields:
        print(f'  ✅ {field}')
"
```

### 2. 测试 API 接口

```bash
curl http://120.55.96.42:8000/api/jobs/475
```

应该能正常返回职位详情，不再报错。

### 3. 在 iOS 应用中测试

重新运行 iOS 应用，打开职位详情页面，应该能正常加载。

## 后续步骤

字段添加成功后，需要重新解析 JD 来填充这些字段的数据：

```bash
cd JobPal-backend
python reparse_all_jds.py
```

这会：
- 重新解析所有职位的 JD 描述
- 提取联系方式信息
- 提取结构化的 JD 内容
- 更新数据库记录

## 文件清单

### 新增文件
- `alembic/versions/20260119_000001_add_contact_fields.py` - Alembic 迁移文件
- `add_contact_fields_direct.py` - Python 直接执行脚本（推荐）
- `add_contact_fields.sql` - SQL 脚本
- `run_migration.sh` - 运行迁移的 Shell 脚本
- `FIX_CONTACT_FIELDS_DATABASE.md` - 本文档

## 注意事项

1. **备份数据库**：虽然只是添加字段（不会删除数据），但建议先备份
2. **生产环境**：在生产环境执行前，先在测试环境验证
3. **字段默认值**：所有新字段都是 `NULL`，不影响现有数据
4. **索引优化**：如果需要频繁查询联系方式，可以考虑添加索引

## 常见问题

### Q: 执行脚本时提示权限错误？
A: 确保数据库用户有 ALTER TABLE 权限

### Q: 字段已存在怎么办？
A: Python 脚本会自动跳过已存在的字段，不会报错

### Q: 如何回滚？
A: 如果使用 Alembic，可以执行：
```bash
alembic downgrade -1
```

如果直接执行 SQL，需要手动删除字段：
```sql
ALTER TABLE jobs DROP COLUMN contact_email;
-- ... 删除其他字段
```
