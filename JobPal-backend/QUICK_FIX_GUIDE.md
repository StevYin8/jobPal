# 爬虫问题快速修复指南

## 🚨 问题

1. **15号后没有定时任务日志** - Scheduler 可能未启动
2. **所有HTTP请求失败** - 网络连接问题

## ⚡ 快速修复（3步）

### 步骤1: 运行修复脚本

```bash
cd JobPal-backend
chmod +x fix_scraper_issues.sh
./fix_scraper_issues.sh
```

这个脚本会自动:
- ✅ 诊断问题
- ✅ 上传修复后的代码
- ✅ 重启应用
- ✅ 测试网络连接
- ✅ 验证 Scheduler 启动

### 步骤2: 查看结果

修复脚本会生成 `diagnosis_output.txt`，查看诊断结果:

```bash
cat diagnosis_output.txt
```

### 步骤3: 验证修复

```bash
# 快速检查状态
./check_scraper_status.sh

# 或手动触发测试
curl -X POST http://47.76.137.150:8000/api/admin/scrape/trigger
```

## 🧪 本地测试定时任务

### 前置条件

确保已安装所有依赖：
```bash
cd JobPal-backend
pip install -r requirements.txt
```

如果只缺少 `apscheduler`：
```bash
pip install apscheduler==3.10.4
```

### 方式1: 使用测试脚本（推荐）

```bash
cd JobPal-backend
./test_scheduler_now.sh
```

### 方式2: 使用 Python 命令

```bash
cd JobPal-backend
python -m tests.test_scraper 17
# 或
python -m tests.test_scraper scheduler
```

### 方式3: 在服务器上测试

```bash
ssh root@47.76.137.150 "cd /var/www/jobpal-backend && source venv/bin/activate && python -m tests.test_scraper 17"
```

这个测试会：
- ✅ 使用真实的配置（从 .env 读取）
- ✅ 立即运行完整的定时任务流程
- ✅ 显示详细的运行日志
- ✅ 保存数据到数据库
- ✅ 显示统计结果

## 📊 检查明天的定时任务

```bash
# 第二天早上运行
./check_scraper_status.sh
```

应该看到:
```
✅ 今天凌晨1点爬虫已运行
✅ 爬虫运行成功
✅ Total jobs found and saved: XX
```

## 🔍 如果还有问题

### 查看详细日志

```bash
ssh root@47.76.137.150 "tail -100 /var/log/jobpal/jobpal.log"
```

### 运行网络测试

```bash
ssh root@47.76.137.150 "cd /var/www/jobpal-backend && source venv/bin/activate && python test_v2ex_connection.py"
```

### 查看完整文档

- `SCRAPER_TOOLS_README.md` - 所有工具的详细说明
- `SCRAPER_ISSUE_DIAGNOSIS.md` - 问题诊断和分析

## 📝 已修复的问题

1. ✅ 改进了错误日志，现在可以看到完整的HTTP错误信息
2. ✅ 添加了堆栈跟踪，便于调试
3. ✅ 创建了完整的诊断工具集
4. ✅ 添加了定时任务测试函数

## 🎯 核心改动

**文件**: `app/services/scraper/sources/v2ex.py`

**改动**: 第1227行，改进错误日志输出

**效果**: 从 "HTTP error on page X:" 变为 "HTTP error on page X: ConnectError (status=XXX) - detailed error message"

## 💡 提示

- 修复脚本是幂等的，可以多次运行
- 所有工具都有 `chmod +x` 后才能执行
- 诊断输出会保存到文件，便于分析
- 测试定时任务不会影响正常的定时调度
