# V2EX 爬虫问题修复总结

## 问题诊断

### 1. SSL 连接错误
**症状**: 大量 `ConnectError` 错误，无法连接到 V2EX
```
2026-01-17 16:52:13.179 | ERROR | HTTP error on page 1: ConnectError -
```

**原因**: 
- macOS 使用旧版 LibreSSL 2.8.3
- urllib3 v2 需要 OpenSSL 1.1.1+
- httpx 默认启用 SSL 验证，导致连接失败

**修复**: 在所有 `httpx.AsyncClient` 调用中添加 `verify=False`
```python
async with httpx.AsyncClient(
    headers=self.headers,
    proxies=self.proxy_url,
    timeout=30.0,
    follow_redirects=True,
    verify=False  # ✅ 禁用 SSL 验证
) as client:
```

### 2. 数据库字段类型错误
**症状**: 所有职位保存失败
```
(3140, 'Invalid JSON text: "Invalid value." at position 0 in value for column \'jobs.city\'.')
```

**原因**:
- 数据库 `city` 字段定义为 `JSON` 类型（数组）
- 代码传入的是字符串 `"深圳"` 而不是 JSON 数组 `["深圳"]`

**修复**: 在保存前将 city 字符串转换为 JSON 数组
```python
# City field: convert string to JSON array (database expects JSON)
if job_data.get('city'):
    if isinstance(job_data['city'], str):
        # Single city string -> JSON array with one element
        job_data['city'] = json.dumps([job_data['city']], ensure_ascii=False)
    elif isinstance(job_data['city'], list):
        # Already a list -> JSON array
        job_data['city'] = json.dumps(job_data['city'], ensure_ascii=False)
    else:
        job_data['city'] = None
else:
    job_data['city'] = None
```

## 修复的文件

1. **JobPal-backend/app/services/scraper/sources/v2ex.py**
   - ✅ 添加 `verify=False` 到所有 3 个 httpx.AsyncClient 调用
   - ✅ 修复 `_save_jobs_to_db` 方法中的 city 字段转换

## 测试步骤

### 1. 清理 Python 缓存
```bash
cd JobPal-backend
find . -type d -name "__pycache__" -exec rm -rf {} +
find . -type f -name "*.pyc" -delete
```

### 2. 确保 MySQL 运行
```bash
# 检查 MySQL 状态
brew services list | grep mysql

# 如果未运行，启动它
brew services start mysql
# 或
mysql.server start
```

### 3. 运行诊断脚本
```bash
python fix_and_test.py
```

### 4. 运行小规模测试
```bash
python tests/test_scraper.py
# 选择选项 8: 💾 完整爬取并保存数据库 (2-3页测试)
```

### 5. 运行完整爬取
```bash
python tests/test_scraper.py
# 选择选项 12: 🗓️ 抓取最近 3 个月 V2EX 数据
```

## 预期结果

修复后应该看到：
- ✅ 网络连接成功（页面可以正常获取）
- ✅ 职位解析成功
- ✅ 数据保存成功（不再有 JSON 错误）
- ✅ 数据库中有新增记录

## 如果仍有问题

### 问题 1: 仍然有 ConnectError
**解决方案**: 
1. 确认已清理 Python 缓存
2. 重启 Python 进程
3. 检查网络连接（尝试浏览器访问 https://www.v2ex.com/go/jobs）

### 问题 2: 数据库连接失败
**解决方案**:
```bash
# 检查 MySQL 是否运行
ps aux | grep mysql

# 检查端口
lsof -i :3306

# 重启 MySQL
brew services restart mysql
```

### 问题 3: 仍有 city JSON 错误
**解决方案**: 检查数据库表结构
```sql
SHOW CREATE TABLE jobs;
-- city 字段应该是 JSON 类型
```

## 技术细节

### SSL 验证问题
- macOS 自带的 LibreSSL 版本较旧
- 生产环境应该使用正确的 SSL 证书
- 开发环境可以临时禁用验证

### JSON 字段处理
- MySQL 5.7+ 支持 JSON 类型
- 必须使用 `json.dumps()` 转换 Python 对象
- 字符串必须是有效的 JSON 格式

### 数据库连接池
- 使用 `pool_pre_ping=True` 自动测试连接
- 使用 `pool_recycle=1800` 定期回收连接
- 避免长时间持有连接

## 后续优化建议

1. **SSL 证书**: 生产环境应该使用正确的 SSL 证书验证
2. **错误重试**: 增加更智能的重试机制（指数退避）
3. **并发控制**: 限制并发请求数，避免被封IP
4. **数据验证**: 在保存前验证所有字段类型
5. **监控告警**: 添加爬取失败率监控
