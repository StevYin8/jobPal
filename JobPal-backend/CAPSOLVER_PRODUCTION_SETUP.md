# CapSolver 线上环境配置指南

## 概述

线上环境配置 CapSolver 需要：
1. 获取 CapSolver API Key
2. 在服务器上配置环境变量
3. 重启服务
4. 测试验证

## 步骤 1: 获取 CapSolver API Key

1. 访问 https://www.capsolver.com/
2. 注册账号
3. 充值（推荐 $5-10，可用很久）
4. 在 Dashboard 复制 API Key（格式：`CAP-xxxxxxxx...`）

## 步骤 2: 配置服务器环境变量

### 方法 A: 使用配置脚本（推荐）

1. SSH 登录到服务器：
   ```bash
   ssh root@your-server-ip
   ```

2. 进入项目目录：
   ```bash
   cd /var/www/jobpal-backend
   ```

3. 运行配置脚本：
   ```bash
   bash setup_capsolver_production.sh
   ```

4. 按提示输入 API Key

### 方法 B: 手动编辑 .env 文件

1. SSH 登录服务器：
   ```bash
   ssh root@your-server-ip
   ```

2. 编辑 .env 文件：
   ```bash
   cd /var/www/jobpal-backend
   nano .env
   ```

3. 添加以下内容（在文件末尾）：
   ```bash
   # CapSolver API Key (for Cloudflare challenge solving)
   CAPSOLVER_API_KEY=CAP-your-actual-api-key-here
   ```

4. 保存并退出（Ctrl+X, Y, Enter）

### 方法 C: 使用 GitHub Secrets（最安全）

如果你不想在服务器上直接存储 API Key，可以使用 GitHub Secrets：

1. 在 GitHub 仓库设置中添加 Secret：
   - 名称：`CAPSOLVER_API_KEY`
   - 值：你的 API Key

2. 更新 `.github/workflows/deploy-backend.yml`：

```yaml
- name: Deploy and restart service
  uses: appleboy/ssh-action@v1.0.3
  with:
    host: ${{ secrets.ECS_HOST }}
    username: ${{ secrets.ECS_USERNAME }}
    key: ${{ secrets.ECS_SSH_KEY }}
    port: 22
    script: |
      cd /var/www/jobpal-backend
      
      # 更新 .env 文件中的 CAPSOLVER_API_KEY
      if grep -q "CAPSOLVER_API_KEY" .env; then
        sed -i 's/CAPSOLVER_API_KEY=.*/CAPSOLVER_API_KEY=${{ secrets.CAPSOLVER_API_KEY }}/' .env
      else
        echo "CAPSOLVER_API_KEY=${{ secrets.CAPSOLVER_API_KEY }}" >> .env
      fi
      
      # ... 其他部署步骤
```

## 步骤 3: 安装依赖（自动）

依赖会在部署时自动安装（已在 `requirements.txt` 中）。

如果需要手动安装：

```bash
cd /var/www/jobpal-backend
source venv/bin/activate
pip install capsolver-python
```

## 步骤 4: 重启服务

```bash
supervisorctl restart jobpal
```

查看服务状态：
```bash
supervisorctl status jobpal
```

## 步骤 5: 验证配置

### 检查环境变量

```bash
cd /var/www/jobpal-backend
source venv/bin/activate
python3 -c "import os; from dotenv import load_dotenv; load_dotenv(); print('API Key:', os.getenv('CAPSOLVER_API_KEY')[:15] + '...' if os.getenv('CAPSOLVER_API_KEY') else 'Not found')"
```

应该输出：
```
API Key: CAP-xxxxxxxxx...
```

### 测试电鸭爬虫

```bash
cd /var/www/jobpal-backend
source venv/bin/activate
python3 tests/scraper/test_eleduck_playwright.py
```

成功的话会看到：
```
✅ CapSolver initialized with API key: CAP-xxxxx...
🔍 Detected Cloudflare challenge, calling CapSolver...
✅ Cloudflare challenge solved successfully!
✅ Found XX job posts!
```

## 步骤 6: 查看日志

```bash
# 实时查看日志
tail -f /var/log/jobpal/jobpal.log

# 查看最近的错误
grep -i "error\|capsolver" /var/log/jobpal/jobpal.log | tail -20
```

## 故障排除

### 问题 1: API Key 未生效

**症状**：
```
ValueError: CapSolver API Key not found!
```

**解决**：
1. 检查 .env 文件是否包含 `CAPSOLVER_API_KEY`
2. 确保没有多余的空格或引号
3. 重启服务：`supervisorctl restart jobpal`

### 问题 2: 依赖未安装

**症状**：
```
ModuleNotFoundError: No module named 'capsolver'
```

**解决**：
```bash
cd /var/www/jobpal-backend
source venv/bin/activate
pip install capsolver-python
supervisorctl restart jobpal
```

### 问题 3: Cloudflare 验证仍然失败

**症状**：
```
❌ CapSolver failed to solve challenge
```

**可能原因**：
1. API Key 错误或余额不足
2. 网络问题
3. Cloudflare 更新了验证方式

**解决**：
1. 登录 CapSolver Dashboard 检查余额和使用记录
2. 查看详细错误日志
3. 联系 CapSolver 支持

### 问题 4: 服务器无法访问 CapSolver API

**症状**：
```
requests.exceptions.ConnectionError
```

**解决**：
1. 检查服务器网络连接
2. 检查防火墙设置
3. 尝试使用代理

## 成本监控

### 查看使用量

登录 CapSolver Dashboard：
- 查看今日/本月使用量
- 查看成功率
- 查看余额

### 设置预算提醒

在 CapSolver Dashboard 中设置：
- 余额低于 $1 时发送邮件提醒
- 每日使用量超过阈值时提醒

### 优化成本

1. **缓存 Cookies**（最重要）
   - 电鸭爬虫已实现 cookies 缓存
   - Cookies 通常有效期 1-7 天
   - 大幅减少验证次数

2. **减少抓取频率**
   - 每天抓取 2-3 次即可
   - 避免频繁触发验证

3. **监控成功率**
   - 如果成功率低于 90%，检查配置
   - 失败会自动退款

## 生产环境最佳实践

### 1. 环境变量管理

```bash
# .env 文件权限设置
chmod 600 /var/www/jobpal-backend/.env
chown root:root /var/www/jobpal-backend/.env
```

### 2. 日志记录

确保记录 CapSolver 使用情况：

```python
logger.info(f"CapSolver: Solving challenge for {url}")
logger.info(f"CapSolver: Success! Cost: ${cost}")
```

### 3. 错误处理

```python
try:
    solution = capsolver.solve(...)
except Exception as e:
    logger.error(f"CapSolver failed: {e}")
    # 回退到手动 cookies 或跳过
```

### 4. 监控告警

设置监控：
- CapSolver 失败率 > 20% 时告警
- 每日成本超过预算时告警
- 余额不足时告警

### 5. 定期检查

每周检查：
- CapSolver 使用量和成本
- 成功率
- 余额

## 部署检查清单

部署前确认：

- [ ] CapSolver API Key 已获取
- [ ] .env 文件已配置
- [ ] requirements.txt 包含 capsolver-python
- [ ] 服务器网络可访问 CapSolver API
- [ ] 已设置余额提醒

部署后验证：

- [ ] 服务正常启动
- [ ] 环境变量正确加载
- [ ] 测试脚本运行成功
- [ ] 日志中无错误
- [ ] CapSolver Dashboard 显示使用记录

## 回滚方案

如果 CapSolver 出现问题，可以临时回退到手动 cookies 方案：

1. 在本地运行：
   ```bash
   python3 get_cookies_now.py
   ```

2. 将生成的 `eleduck_cookies.json` 上传到服务器：
   ```bash
   scp eleduck_cookies.json root@your-server:/var/www/jobpal-backend/
   ```

3. 爬虫会自动使用 cookies，无需 CapSolver

## 联系支持

- CapSolver 文档: https://docs.capsolver.com/
- CapSolver Discord: https://discord.gg/capsolver
- CapSolver 邮箱: support@capsolver.com

---

**提示**：首次配置建议在测试环境验证后再部署到生产环境。
