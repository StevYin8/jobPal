# 电鸭 Cloudflare 验证解决方案 - 文件导航

## 📁 文件列表

### 📘 文档

1. **CAPSOLVER_QUICKSTART.md** - ⭐ 从这里开始
   - 5分钟快速开始指南
   - 3步完成配置
   - 适合新手

2. **ELEDUCK_CLOUDFLARE_SOLUTION.md** - 完整方案对比
   - 所有解决方案对比
   - 最佳实践
   - 常见问题

3. **CAPSOLVER_SETUP.md** - 详细设置说明
   - 深入的技术细节
   - 多种使用方法
   - 故障排除

### 💻 代码

4. **eleduck_capsolver_integration.py** - 完整集成示例
   - 可直接运行的测试脚本
   - 包含所有核心功能
   - 详细注释

5. **get_cookies_now.py** - 手动获取 cookies（免费方案）
   - 无需 CapSolver
   - 适合偶尔使用

### 🛠️ 工具

6. **setup_capsolver.sh** - 自动安装脚本
   - 一键安装依赖
   - 检查配置

7. **requirements.txt** - 已更新
   - 包含 capsolver-python

8. **.env.example** - 已更新
   - 包含 CAPSOLVER_API_KEY 配置

## 🚀 快速开始（3步）

### 步骤 1: 获取 API Key

访问 https://www.capsolver.com/
- 注册账号
- 充值 $1
- 复制 API Key

### 步骤 2: 安装配置

```bash
# 安装依赖
cd JobPal-backend
pip3 install capsolver-python

# 配置 API Key
echo "CAPSOLVER_API_KEY=CAP-your-api-key" >> .env
```

### 步骤 3: 测试

```bash
python3 eleduck_capsolver_integration.py
```

## 📊 方案对比

| 方案 | 成本 | 自动化 | 推荐度 |
|------|------|--------|--------|
| **CapSolver API** | $1/年 | 100% | ⭐⭐⭐⭐⭐ |
| 手动 Cookies | 免费 | 50% | ⭐⭐⭐ |
| 代理服务 | $5-50/月 | 80% | ⭐⭐ |

## 💡 推荐阅读顺序

1. **新手**：
   - CAPSOLVER_QUICKSTART.md
   - 运行 eleduck_capsolver_integration.py
   - 查看 ELEDUCK_CLOUDFLARE_SOLUTION.md

2. **有经验**：
   - ELEDUCK_CLOUDFLARE_SOLUTION.md
   - 阅读 eleduck_capsolver_integration.py 源码
   - 集成到现有代码

3. **预算有限**：
   - 运行 get_cookies_now.py
   - 查看 CAPSOLVER_QUICKSTART.md 的替代方案

## 🆘 需要帮助？

1. 查看 ELEDUCK_CLOUDFLARE_SOLUTION.md 的"常见问题"部分
2. 检查日志输出
3. 访问 CapSolver 文档: https://docs.capsolver.com/
4. 加入 CapSolver Discord: https://discord.gg/capsolver

## 📝 核心代码示例

```python
import capsolver
import os

# 配置
capsolver.api_key = os.getenv("CAPSOLVER_API_KEY")

# 解决验证
solution = capsolver.solve({
    "type": "AntiTurnstileTaskProxyLess",
    "websiteURL": "https://eleduck.com/jobs-channel",
    "websiteKey": "0x4AAAAAAA...",  # 从页面提取
})

# 获取 token
token = solution['token']

# 注入到页面
await page.evaluate(f"""
    document.querySelector('[name="cf-turnstile-response"]').value = '{token}';
    document.querySelector('form').submit();
""")
```

## ✅ 验证成功标志

运行测试脚本后，你应该看到：

```
✅ CapSolver initialized with API key: CAP-xxxxx...
📡 Navigating to https://eleduck.com/jobs-channel...
🔍 Detected Cloudflare challenge, calling CapSolver...
📝 Found sitekey: 0x4AAAAAAA...
🚀 Calling CapSolver API...
✅ Got solution token: 03AGdBq27...
✅ Cloudflare challenge solved successfully!
✅ Found 20 job posts!
```

## 💰 成本估算

- 每天抓取 3 次
- 每月约 90 次验证
- 每次 $0.001
- **每月成本：$0.09**
- **每年成本：约 $1**

实际成本更低（cookies 复用）

---

**开始使用**：打开 `CAPSOLVER_QUICKSTART.md`
