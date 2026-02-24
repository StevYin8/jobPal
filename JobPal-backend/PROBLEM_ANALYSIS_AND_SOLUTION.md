# 爬虫系统卡死问题分析与解决方案

## 📊 问题分析

### 日志关键信息

从2026-02-23的日志分析：

```
01:00:00 - 调度任务开始
01:00:00 - Eleduck启动
02:19:41 - Eleduck完成（耗时1小时18分钟）
02:19:41 - GuoPin启动
02:34:44 - GuoPin完成（耗时15分钟）
02:34:44 - 阿里巴巴启动
03:24:12 - 阿里巴巴超时失败（耗时49分钟）
03:24:17 - 腾讯启动
03:30:43 - 腾讯超时失败（耗时6分钟）
03:30:48 - 字节跳动启动
03:47:01 - 字节跳动超时失败（耗时16分钟）
03:47:06 - 美团启动
04:31:12 - 美团超时失败（耗时44分钟）
04:31:17 - 百度启动
06:16:18 - 百度超时失败（耗时1小时45分钟）
06:16:24 - 拼多多启动
次日09:32:33 - 系统重启（拼多多运行了27小时！）
```

### 核心问题

1. **浏览器初始化超时但未清理**
   - 每个爬虫都在 `_init_browser` 阶段卡住
   - 超时时间设置为180秒（3分钟）
   - 超时后浏览器进程未正确关闭

2. **拼多多爬虫卡死27小时**
   - 从06:16:24开始，一直到次日09:32系统重启
   - 期间CPU占用100%
   - 浏览器进程累积，内存耗尽

3. **串行执行无总体超时**
   - 11个爬虫串行执行
   - 单个卡死会阻塞整个流程
   - 没有任务级别的超时保护

4. **僵尸进程累积**
   ```
   Eleduck超时 → 僵尸进程1
   GuoPin超时 → 僵尸进程2
   阿里巴巴超时 → 僵尸进程3
   ...
   拼多多卡死 → 僵尸进程N + CPU 100%
   ```

## 🔧 解决方案

### 方案概览

| 方案 | 优先级 | 实施难度 | 效果 | 实施时间 |
|------|--------|----------|------|----------|
| 1. 禁用问题爬虫 | P0 | 低 | 立即生效 | 5分钟 |
| 2. 减少超时时间 | P0 | 低 | 显著改善 | 10分钟 |
| 3. 添加任务超时 | P1 | 中 | 根本解决 | 30分钟 |
| 4. 进程监控清理 | P1 | 低 | 持续保护 | 15分钟 |
| 5. 改进资源管理 | P2 | 高 | 长期优化 | 2小时 |

### 快速修复（立即执行）

#### 步骤1: 运行快速修复脚本

```bash
cd JobPal-backend
./quick_fix.sh
```

这个脚本会自动：
- ✅ 备份原文件
- ✅ 减少页面加载超时（15s→5s, 180s→30s）
- ✅ 临时禁用所有公司爬虫
- ✅ 创建浏览器进程清理脚本
- ✅ 创建监控脚本

#### 步骤2: 清理现有僵尸进程

```bash
./cleanup_browsers.sh
```

#### 步骤3: 重启服务

```bash
# 如果使用systemd
systemctl restart jobpal

# 或者手动重启
pkill -f "python.*main.py"
python main.py
```

#### 步骤4: 监控执行

```bash
# 实时监控
./monitor_scrapers.sh

# 查看日志
tail -f /var/log/jobpal/jobpal.log | grep -E "completed|failed|TIMEOUT"
```

### 预期效果

修复后的执行时间：

```
01:00:00 - 调度任务开始
01:00:00 - Eleduck启动
01:10:00 - Eleduck完成（10分钟，原1小时18分钟）
01:10:05 - GuoPin启动
01:25:00 - GuoPin完成（15分钟，保持不变）
01:25:05 - 任务完成（总计25分钟，原27小时+）
```

### 详细修复说明

#### 修复1: 减少超时时间

**问题**: 页面加载超时15秒太长，浏览器初始化超时180秒更是过长

**修复**:
```python
# 修改前
await page.goto(url, timeout=15000)  # 15秒
self._browser = await asyncio.wait_for(..., timeout=180)  # 180秒

# 修改后
await page.goto(url, timeout=5000)   # 5秒
self._browser = await asyncio.wait_for(..., timeout=30)  # 30秒
```

**影响**: 所有爬虫文件中的超时设置

#### 修复2: 禁用问题爬虫

**问题**: 公司爬虫不稳定，经常超时

**修复**:
```python
# app/services/scheduler.py
ENABLED_COMPANIES = [
    # 全部注释掉，只保留Eleduck和GuoPin
]
```

**影响**: 暂时只运行Eleduck和GuoPin两个相对稳定的爬虫

#### 修复3: 添加任务级超时（推荐后续实施）

**问题**: 单个任务卡死会阻塞整个流程

**修复**:
```python
# 为每个爬虫任务添加超时控制
try:
    result = await asyncio.wait_for(
        run_scraper_task(),
        timeout=600  # 10分钟
    )
except asyncio.TimeoutError:
    logger.error("Task timeout, cleaning up...")
    await cleanup_resources()
```

**影响**: 每个爬虫任务独立超时，互不影响

#### 修复4: 进程监控和清理

**问题**: 僵尸进程累积导致资源耗尽

**修复**: 创建监控脚本，定期清理僵尸进程

```bash
# cleanup_browsers.sh
pkill -9 chrome
pkill -9 chromium

# 查找孤儿进程并清理
for pid in $(pgrep -f 'chrome|chromium'); do
    ppid=$(ps -o ppid= -p $pid | tr -d ' ')
    if [ -z "$ppid" ] || ! ps -p $ppid > /dev/null 2>&1; then
        kill -9 $pid
    fi
done
```

## 📈 监控指标

### 关键指标

1. **任务执行时间**
   - Eleduck: 应在10分钟内完成
   - GuoPin: 应在15分钟内完成
   - 总计: 应在30分钟内完成

2. **浏览器进程数量**
   - 正常: 0-2个
   - 警告: 3-5个
   - 危险: >5个

3. **CPU使用率**
   - 正常: <50%
   - 警告: 50-80%
   - 危险: >80%

4. **内存使用率**
   - 正常: <2GB
   - 警告: 2-4GB
   - 危险: >4GB

### 监控命令

```bash
# 1. 查看任务执行情况
tail -f /var/log/jobpal/jobpal.log | grep -E "Starting|completed|failed"

# 2. 监控浏览器进程
watch -n 5 'ps aux | grep -E "chrome|chromium" | grep -v grep | wc -l'

# 3. 监控资源使用
top -p $(pgrep -f "python.*main.py" | head -1)

# 4. 使用监控脚本
./monitor_scrapers.sh
```

## 🔄 回滚方案

如果修复后仍有问题：

```bash
# 1. 恢复原文件
cp app/services/scheduler.py.backup app/services/scheduler.py

# 2. 停止服务
systemctl stop jobpal

# 3. 清理所有浏览器进程
pkill -9 chrome
pkill -9 chromium
pkill -9 playwright

# 4. 清理日志
echo "" > /var/log/jobpal/jobpal.log

# 5. 重启服务
systemctl start jobpal
```

## 📝 验证清单

修复完成后，验证以下项目：

- [ ] 快速修复脚本执行成功
- [ ] 僵尸进程已清理
- [ ] 服务已重启
- [ ] 日志中没有TIMEOUT错误
- [ ] 浏览器进程数量正常（<3个）
- [ ] CPU使用率正常（<50%）
- [ ] 任务在30分钟内完成
- [ ] 监控脚本正常运行

## 🚀 长期优化建议

1. **使用任务队列**
   - 引入Celery或RQ
   - 每个爬虫独立任务
   - 支持重试和超时控制

2. **容器化部署**
   - 每个爬虫独立容器
   - 资源限制和隔离
   - 自动重启和健康检查

3. **分布式爬虫**
   - 多机器并行执行
   - 负载均衡
   - 故障转移

4. **监控和告警**
   - Prometheus + Grafana
   - 实时告警
   - 性能分析

5. **使用无头浏览器服务**
   - Browserless
   - Selenium Grid
   - 统一管理浏览器资源

## 📞 支持

如有问题，请查看：
- `URGENT_FIX_GUIDE.md` - 紧急修复指南
- `SCRAPER_TIMEOUT_FIX.md` - 超时修复详细说明
- `fix_scraper_timeout.py` - 超时管理工具

或运行监控脚本获取实时状态：
```bash
./monitor_scrapers.sh
```
