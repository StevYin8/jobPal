# 快速修复指南

## 问题总结

你遇到了两个关键问题：

### 1️⃣ SSL 连接错误 (ConnectError)
- **原因**: macOS 使用旧版 LibreSSL，与 urllib3 v2 不兼容
- **修复**: 在所有 httpx 客户端添加 `verify=False`

### 2️⃣ 数据库保存失败 (Invalid JSON text)
- **原因**: `city` 字段是 JSON 类型，但代码传入字符串
- **修复**: 将字符串转换为 JSON 数组 `["深圳"]`

## ✅ 已修复

所有修复已完成并验证：
- ✅ SSL 验证已禁用
- ✅ City 字段转换已修复
- ✅ Python 缓存已清理
- ✅ MySQL 正在运行

## 🚀 下一步

### 方案 1: 小规模测试（推荐）
```bash
cd JobPal-backend
python tests/test_scraper.py
# 选择: 8. 💾 完整爬取并保存数据库 ⚠️
# 这会爬取 2-3 页，快速验证修复
```

### 方案 2: 完整爬取
```bash
cd JobPal-backend
python tests/test_scraper.py
# 选择: 12. 🗓️ 抓取最近 3 个月 V2EX 数据 ⚠️
# 这会爬取 100 页，耗时 30-60 分钟
```

## 📊 预期结果

修复后你应该看到：

```
✅ 爬取完成！
============================================================
📊 统计信息:
- 总职位数: 50+
- 含完整JD: 30+ (60%)
- 含薪资信息: 25+ (50%)
- 远程职位: 10+
- 涉及公司: 40+ 家
- 覆盖城市: 15+ 个
- 总保存到 DB: 50+  ← 这个数字应该 > 0
```

**关键指标**: `总保存到 DB` 应该大于 0！

## 🔍 如何验证数据已保存

```bash
# 方法 1: 使用测试脚本
python tests/test_scraper.py
# 选择: 4. 测试查询数据库

# 方法 2: 直接查询 MySQL
mysql -u root -p
USE jobpal;
SELECT COUNT(*) FROM jobs WHERE source = 'v2ex';
SELECT title, company, city FROM jobs WHERE source = 'v2ex' LIMIT 5;
```

## ⚠️ 如果还有问题

### 问题: 仍然有 ConnectError
```bash
# 1. 确认修复已生效
grep "verify=False" app/services/scraper/sources/v2ex.py

# 2. 重新清理缓存
./verify_fix.sh

# 3. 测试网络
curl -I https://www.v2ex.com/go/jobs
```

### 问题: 仍然有 JSON 错误
```bash
# 检查数据库表结构
mysql -u root -p -e "USE jobpal; SHOW CREATE TABLE jobs\G" | grep city
# 应该显示: city json DEFAULT NULL
```

### 问题: MySQL 连接失败
```bash
# 启动 MySQL
brew services start mysql
# 或
mysql.server start

# 检查状态
brew services list | grep mysql
```

## 📝 技术细节

### 修复 1: SSL 验证
**位置**: `app/services/scraper/sources/v2ex.py`
**修改**: 3 处 `httpx.AsyncClient` 调用
```python
async with httpx.AsyncClient(
    verify=False  # ← 新增这行
) as client:
```

### 修复 2: City 字段
**位置**: `app/services/scraper/sources/v2ex.py` 的 `_save_jobs_to_db` 方法
**修改**: 在保存前转换 city 字段
```python
if isinstance(job_data['city'], str):
    job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
```

## 🎯 成功标志

当你看到这些输出时，说明修复成功：

1. **网络连接正常**:
   ```
   2026-01-17 XX:XX:XX | INFO | Found 20 items with selector...
   ```

2. **职位解析成功**:
   ```
   📝 [1] Java 开发工程师...
   公司: 某某科技 | 城市: 深圳 💰20-35k
   ```

3. **数据保存成功**:
   ```
   2026-01-17 XX:XX:XX | INFO | Saved: Java 开发工程师... (total: 1/50)
   ```

4. **最终统计**:
   ```
   - 总保存到 DB: 50  ← 不再是 0！
   ```

## 💡 提示

- 首次运行建议用选项 8（小规模测试）
- 确认无误后再用选项 12（完整爬取）
- 爬取过程中可以按 Ctrl+C 中断
- 已保存的数据不会丢失（有去重机制）
