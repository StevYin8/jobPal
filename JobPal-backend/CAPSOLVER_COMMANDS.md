# CapSolver 快速命令参考

## 🚀 快速配置（3步）

### 1. 获取 API Key
访问 https://www.capsolver.com/ → 注册 → 充值 $5 → 复制 API Key

### 2. SSH 登录服务器
```bash
ssh root@your-server-ip
cd /var/www/jobpal-backend
```

### 3. 配置并重启
```bash
# 方法 A: 使用脚本（推荐）
bash setup_capsolver_production.sh

# 方法 B: 手动编辑
echo "CAPSOLVER_API_KEY=CAP-your-key" >> .env

# 重启服务
supervisorctl restart jobpal
```

## 📋 常用命令

### 检查配置
```bash
# 查看 API Key（前15个字符）
cd /var/www/jobpal-backend
source venv/bin/activate
python3 -c "import os; from dotenv import load_dotenv; load_dotenv(); print(os.getenv('CAPSOLVER_API_KEY', 'Not found')[:15])"
```

### 测试爬虫
```bash
cd /var/www/jobpal-backend
source venv/bin/activate
python3 tests/scraper/test_eleduck_playwright.py
```

### 查看日志
```bash
# 实时日志
tail -f /var/log/jobpal/jobpal.log

# 搜索 CapSolver 相关日志
grep -i capsolver /var/log/jobpal/jobpal.log | tail -20

# 搜索错误
grep -i "error\|failed" /var/log/jobpal/jobpal.log | tail -20
```

### 服务管理
```bash
# 重启服务
supervisorctl restart jobpal

# 查看状态
supervisorctl status jobpal

# 停止服务
supervisorctl stop jobpal

# 启动服务
supervisorctl start jobpal
```

### 手动安装依赖
```bash
cd /var/www/jobpal-backend
source venv/bin/activate
pip install capsolver-python
```

## 🔧 故障排除命令

### 检查依赖是否安装
```bash
cd /var/www/jobpal-backend
source venv/bin/activate
python3 -c "import capsolver; print('✅ capsolver installed')"
```

### 检查 .env 文件
```bash
cd /var/www/jobpal-backend
cat .env | grep CAPSOLVER
```

### 测试 CapSolver API 连接
```bash
cd /var/www/jobpal-backend
source venv/bin/activate
python3 -c "
import capsolver
import os
from dotenv import load_dotenv
load_dotenv()
capsolver.api_key = os.getenv('CAPSOLVER_API_KEY')
print('API Key:', capsolver.api_key[:15] + '...' if capsolver.api_key else 'Not found')
print('Testing connection...')
# 简单测试（不会消耗额度）
print('✅ Configuration OK')
"
```

### 清理并重新部署
```bash
cd /var/www/jobpal-backend
supervisorctl stop jobpal
rm -rf venv
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
supervisorctl start jobpal
```

## 📊 监控命令

### 查看今日使用量
登录 CapSolver Dashboard: https://dashboard.capsolver.com/

### 查看余额
Dashboard → Balance

### 查看成功率
Dashboard → Statistics

## 🔄 更新配置

### 更新 API Key
```bash
cd /var/www/jobpal-backend
nano .env
# 修改 CAPSOLVER_API_KEY=新的key
# Ctrl+X, Y, Enter 保存
supervisorctl restart jobpal
```

### 从 GitHub 重新部署
```bash
# 在本地推送代码
git add .
git commit -m "Update CapSolver config"
git push origin main

# GitHub Actions 会自动部署
# 或手动触发：GitHub → Actions → Deploy Backend → Run workflow
```

## 🆘 紧急回退

### 使用手动 Cookies（临时方案）
```bash
# 在本地运行
python3 JobPal-backend/get_cookies_now.py

# 上传到服务器
scp eleduck_cookies.json root@your-server:/var/www/jobpal-backend/

# 爬虫会自动使用 cookies
```

### 禁用 CapSolver
```bash
cd /var/www/jobpal-backend
nano .env
# 注释掉或删除 CAPSOLVER_API_KEY 行
supervisorctl restart jobpal
```

## 📝 一键脚本

### 完整配置脚本
```bash
#!/bin/bash
# 保存为 setup_all.sh

cd /var/www/jobpal-backend

# 1. 配置 API Key
echo "请输入 CapSolver API Key:"
read CAPSOLVER_KEY
echo "CAPSOLVER_API_KEY=$CAPSOLVER_KEY" >> .env

# 2. 安装依赖
source venv/bin/activate
pip install capsolver-python -q

# 3. 重启服务
supervisorctl restart jobpal

# 4. 等待启动
sleep 3

# 5. 查看日志
echo "=== 最近日志 ==="
tail -20 /var/log/jobpal/jobpal.log

echo "✅ 配置完成！"
```

### 测试脚本
```bash
#!/bin/bash
# 保存为 test_capsolver.sh

cd /var/www/jobpal-backend
source venv/bin/activate

echo "=== 测试 CapSolver 配置 ==="
python3 -c "
import os
from dotenv import load_dotenv
load_dotenv()
key = os.getenv('CAPSOLVER_API_KEY')
if key:
    print(f'✅ API Key: {key[:15]}...')
else:
    print('❌ API Key not found')
"

echo ""
echo "=== 测试电鸭爬虫 ==="
python3 tests/scraper/test_eleduck_playwright.py
```

## 💡 提示

- 首次配置后建议立即测试
- 定期检查 CapSolver 余额（每周）
- 保存 API Key 到密码管理器
- 设置余额低于 $1 时的邮件提醒
- 监控每日成本，异常时及时处理

## 📞 获取帮助

- 查看详细文档: `CAPSOLVER_PRODUCTION_SETUP.md`
- CapSolver 支持: https://discord.gg/capsolver
- 查看日志: `tail -f /var/log/jobpal/jobpal.log`
