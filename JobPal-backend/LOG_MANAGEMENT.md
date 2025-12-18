# JobPal 日志管理指南

## 📋 概述

JobPal 后端使用多层日志管理策略，确保日志不会占满磁盘空间。

## 🔧 日志配置

### 1. 应用日志（Loguru）

**位置**: `/var/log/jobpal/jobpal.log`

**自动管理**:
- ✅ 每 10MB 自动轮转
- ✅ 保留 7 天
- ✅ 自动压缩为 .gz
- ✅ 异步写入，不影响性能

**配置位置**: `app/main.py`

```python
logger.add(
    f"{log_dir}/jobpal.log",
    rotation="10 MB",      # 每 10MB 轮转
    retention="7 days",    # 保留 7 天
    compression="gz",      # 压缩旧日志
    enqueue=True           # 异步写入
)
```

### 2. Supervisor 日志

**位置**: 
- `/var/log/supervisor/jobpal-stdout.log`
- `/var/log/supervisor/jobpal-stderr.log`

**需要配置**: 在 supervisor 配置文件中添加：

```ini
[program:jobpal]
stdout_logfile_maxbytes=50MB
stdout_logfile_backups=10
stderr_logfile_maxbytes=50MB
stderr_logfile_backups=10
```

### 3. 系统级日志轮转（Logrotate）

**配置文件**: `/etc/logrotate.d/jobpal`

自动处理所有 JobPal 相关日志。

## 🚀 快速设置

### 方法 1: 一键部署（推荐）

在**本地**运行：

```bash
bash deploy_log_management.sh
```

### 方法 2: 手动设置

在**服务器**上运行：

```bash
cd /var/www/jobpal-backend
bash setup_log_management.sh
```

## 🧹 日志清理

### 自动清理

设置完成后，系统会**每天凌晨 3:00** 自动清理超过 7 天的日志。

### 手动清理

```bash
# 在服务器上运行
bash /var/www/jobpal-backend/scripts/cleanup_logs.sh
```

### 查看清理日志

```bash
tail -f /var/log/jobpal-cleanup.log
```

## 📊 监控日志

### 查看实时日志

```bash
# 应用日志
tail -f /var/log/jobpal/jobpal.log

# Supervisor 标准输出
tail -f /var/log/supervisor/jobpal-stdout.log

# Supervisor 错误输出
tail -f /var/log/supervisor/jobpal-stderr.log
```

### 查看日志大小

```bash
# 查看所有日志目录大小
du -sh /var/log/jobpal /var/log/supervisor

# 查看磁盘使用情况
df -h /
```

### 查看最近的日志文件

```bash
ls -lh /var/log/jobpal/
ls -lh /var/log/supervisor/ | grep jobpal
```

## 🔍 故障排查

### 检查定时任务

```bash
# 查看 cron 任务
crontab -l | grep cleanup

# 查看 cron 执行日志
tail -f /var/log/cron
```

### 检查 logrotate

```bash
# 测试配置
logrotate -d /etc/logrotate.d/jobpal

# 强制执行一次
logrotate -f /etc/logrotate.d/jobpal
```

### 磁盘空间不足

如果磁盘已经快满了：

```bash
# 1. 立即清理旧日志
find /var/log -name "*.gz" -mtime +3 -delete
find /var/log -name "*.log.*" -mtime +3 -delete

# 2. 清理 JobPal 日志
bash /var/www/jobpal-backend/scripts/cleanup_logs.sh

# 3. 清理系统日志
journalctl --vacuum-time=3d
```

## ⚙️ 自定义配置

### 修改保留天数

编辑 `scripts/cleanup_logs.sh`:

```bash
RETENTION_DAYS=7  # 改为你想要的天数
```

### 修改清理时间

```bash
# 编辑 crontab
crontab -e

# 修改时间（例如改为每天凌晨 2 点）
0 2 * * * /var/www/jobpal-backend/scripts/cleanup_logs.sh >> /var/log/jobpal-cleanup.log 2>&1
```

### 修改日志轮转大小

编辑 `app/main.py`:

```python
rotation="10 MB",  # 改为 "20 MB" 或其他大小
```

## 📈 最佳实践

1. **定期检查**: 每周检查一次磁盘使用情况
2. **监控告警**: 设置磁盘使用率告警（推荐 80%）
3. **日志分析**: 使用 ELK 或 Loki 等工具集中管理日志
4. **备份重要日志**: 在清理前备份重要的错误日志

## 🆘 紧急情况

如果服务因为磁盘满而停止：

```bash
# 1. SSH 到服务器
ssh root@120.55.96.42

# 2. 立即清理日志
rm -f /var/log/jobpal/*.log.*.gz
rm -f /var/log/supervisor/*.log.*

# 3. 重启服务
supervisorctl restart jobpal

# 4. 设置日志管理
bash /var/www/jobpal-backend/setup_log_management.sh
```

## 📚 相关文件

- `scripts/cleanup_logs.sh` - 日志清理脚本
- `setup_log_management.sh` - 一键设置脚本
- `app/main.py` - 应用日志配置
- `/etc/logrotate.d/jobpal` - 系统日志轮转配置
