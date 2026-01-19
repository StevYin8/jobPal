# 添加缺失的 application_url 字段

## 问题

API 报错：`Unknown column 'jobs.application_url' in 'field list'`

## 原因

经过检查，发现 `jobs` 表中大部分联系方式字段都已存在：
- ✅ `contact_email` - 已存在
- ✅ `contact_phone` - 已存在
- ✅ `contact_wechat` - 已存在
- ✅ `company_address` - 已存在
- ✅ `company_intro` - 已存在
- ✅ `job_requirements` - 已存在
- ✅ `job_responsibilities` - 已存在
- ❌ `application_url` - **缺失**

只需要添加 `application_url` 这一个字段。

## 解决方案

### 方法 1：使用 Python 脚本（推荐）

```bash
cd JobPal-backend
python add_contact_fields_direct.py
```

### 方法 2：使用快速脚本

```bash
cd JobPal-backend
./add_missing_field.sh
```

### 方法 3：直接执行 SQL

```bash
cd JobPal-backend
mysql -u root -p jobpal < add_contact_fields.sql
```

或手动执行：

```sql
USE jobpal;
ALTER TABLE jobs ADD COLUMN application_url VARCHAR(1024) NULL COMMENT '官方投递链接';
```

### 方法 4：使用 Alembic 迁移

```bash
cd JobPal-backend
alembic upgrade head
```

## 验证

添加完成后，测试 API：

```bash
curl http://120.55.96.42:8000/api/jobs/475
```

应该能正常返回，不再报错。

## 注意

之前的文档和脚本误以为需要添加所有联系方式字段，实际上只需要添加 `application_url` 一个字段即可。其他字段都已经在数据库中存在了。
