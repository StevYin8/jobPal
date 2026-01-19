# 依赖问题修复

## 问题

运行定时任务测试时出现错误：
```
ModuleNotFoundError: No module named 'apscheduler'
```

## 原因

本地虚拟环境缺少 `apscheduler` 依赖包。

## 解决方案

### 方式1: 安装单个依赖（快速）

```bash
pip install apscheduler==3.10.4
```

### 方式2: 安装所有依赖（推荐）

```bash
cd JobPal-backend
pip install -r requirements.txt
```

### 方式3: 使用安装脚本

```bash
cd JobPal-backend
./install_dependencies.sh
```

## 验证安装

```bash
python -c "import apscheduler; print(apscheduler.__version__)"
```

应该输出：`3.10.4`

## 现在可以运行测试了

```bash
# 方式1: 命令行参数
python -m tests.test_scraper 17

# 方式2: 交互式菜单
python -m tests.test_scraper
# 然后选择 17

# 方式3: 快速脚本
./test_scheduler_now.sh
```

## 其他可能缺失的依赖

如果遇到其他 `ModuleNotFoundError`，运行：

```bash
pip install -r requirements.txt
```

这会安装所有必需的依赖：
- fastapi
- sqlalchemy
- httpx
- beautifulsoup4
- playwright
- apscheduler
- 等等...

## 注意事项

1. **虚拟环境**: 确保在正确的虚拟环境中安装
   ```bash
   which python
   # 应该显示虚拟环境路径
   ```

2. **服务器环境**: 服务器上的依赖已经完整，这个问题只存在于本地开发环境

3. **LibreSSL 警告**: 
   ```
   NotOpenSSLWarning: urllib3 v2 only supports OpenSSL 1.1.1+
   ```
   这只是警告，不影响功能。如果想消除警告，可以：
   ```bash
   pip install urllib3<2
   ```
