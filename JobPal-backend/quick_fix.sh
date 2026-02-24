#!/bin/bash
# 爬虫卡死问题快速修复脚本
# 使用方式: bash quick_fix.sh

set -e

echo "=========================================="
echo "爬虫卡死问题快速修复"
echo "=========================================="
echo ""

# 1. 备份原文件
echo "[1/5] 备份原文件..."
cp app/services/scheduler.py app/services/scheduler.py.backup
echo "✓ 已备份 scheduler.py"

# 2. 批量替换超时时间
echo ""
echo "[2/5] 减少页面加载超时时间..."

# 将15秒改为5秒
find app/services/scraper -name "*.py" -type f -exec sed -i.bak 's/timeout=15000/timeout=5000/g' {} \;
echo "✓ 已将 timeout=15000 改为 timeout=5000"

# 将180秒改为30秒
find app/services/scraper -name "*.py" -type f -exec sed -i.bak 's/timeout=180000/timeout=30000/g' {} \;
echo "✓ 已将 timeout=180000 改为 timeout=30000"

# 清理备份文件
find app/services/scraper -name "*.py.bak" -delete

# 3. 禁用问题爬虫
echo ""
echo "[3/5] 临时禁用问题爬虫..."

# 使用Python脚本修改ENABLED_COMPANIES列表
python3 << 'EOF'
import re

with open('app/services/scheduler.py', 'r') as f:
    content = f.read()

# 查找ENABLED_COMPANIES列表并注释掉问题爬虫
pattern = r'ENABLED_COMPANIES = \[(.*?)\]'
match = re.search(pattern, content, re.DOTALL)

if match:
    old_list = match.group(0)
    
    # 只保留稳定的爬虫，注释掉其他的
    new_list = '''ENABLED_COMPANIES = [
        # 临时禁用以下爬虫，避免卡死问题
        # "alibaba",
        # "tencent",
        # "bytedance",
        # "meituan",
        # "baidu",
        # "pinduoduo",    # 主要问题源 - 运行27小时
        # "didi",
        # "kuaishou",
        # "xiaomi",
        # "bilibili",
        # "xiaohongshu",
    ]'''
    
    content = content.replace(old_list, new_list)
    
    with open('app/services/scheduler.py', 'w') as f:
        f.write(content)
    
    print("✓ 已禁用所有公司爬虫")
else:
    print("⚠ 未找到ENABLED_COMPANIES列表")
EOF

# 4. 创建进程清理脚本
echo ""
echo "[4/5] 创建浏览器进程清理脚本..."

cat > cleanup_browsers.sh << 'SCRIPT'
#!/bin/bash
# 清理僵尸浏览器进程

echo "Cleaning up zombie browser processes..."

# 杀死所有Chrome/Chromium进程
pkill -9 chrome 2>/dev/null || true
pkill -9 chromium 2>/dev/null || true
pkill -9 playwright 2>/dev/null || true

# 查找孤儿进程
for pid in $(pgrep -f 'chrome|chromium' 2>/dev/null); do
    ppid=$(ps -o ppid= -p $pid 2>/dev/null | tr -d ' ')
    if [ -z "$ppid" ] || ! ps -p $ppid > /dev/null 2>&1; then
        echo "Killing orphan browser process: $pid"
        kill -9 $pid 2>/dev/null || true
    fi
done

echo "✓ Cleanup completed"
SCRIPT

chmod +x cleanup_browsers.sh
echo "✓ 已创建 cleanup_browsers.sh"

# 5. 创建监控脚本
echo ""
echo "[5/5] 创建监控脚本..."

cat > monitor_scrapers.sh << 'SCRIPT'
#!/bin/bash
# 监控爬虫执行情况

echo "=========================================="
echo "爬虫监控"
echo "=========================================="
echo ""

# 浏览器进程数量
browser_count=$(ps aux | grep -E 'chrome|chromium' | grep -v grep | wc -l)
echo "浏览器进程数量: $browser_count"

if [ $browser_count -gt 5 ]; then
    echo "⚠ 警告: 浏览器进程过多，可能存在泄漏"
fi

echo ""

# Python进程CPU使用率
python_pid=$(pgrep -f "python.*main.py" | head -1)
if [ -n "$python_pid" ]; then
    cpu_usage=$(ps -p $python_pid -o %cpu= | tr -d ' ')
    mem_usage=$(ps -p $python_pid -o %mem= | tr -d ' ')
    echo "Python进程 (PID: $python_pid)"
    echo "  CPU: ${cpu_usage}%"
    echo "  内存: ${mem_usage}%"
    
    if (( $(echo "$cpu_usage > 80" | bc -l) )); then
        echo "  ⚠ 警告: CPU使用率过高"
    fi
else
    echo "Python进程未运行"
fi

echo ""

# 最近的日志
echo "最近的爬虫日志:"
tail -20 /var/log/jobpal/jobpal.log 2>/dev/null | grep -E "completed|failed|TIMEOUT|ERROR" || echo "无日志文件"

echo ""
echo "=========================================="
SCRIPT

chmod +x monitor_scrapers.sh
echo "✓ 已创建 monitor_scrapers.sh"

# 完成
echo ""
echo "=========================================="
echo "修复完成！"
echo "=========================================="
echo ""
echo "已完成以下修复:"
echo "  1. ✓ 备份原文件到 scheduler.py.backup"
echo "  2. ✓ 减少页面加载超时时间 (15s→5s, 180s→30s)"
echo "  3. ✓ 临时禁用所有公司爬虫"
echo "  4. ✓ 创建浏览器进程清理脚本"
echo "  5. ✓ 创建监控脚本"
echo ""
echo "下一步操作:"
echo "  1. 清理现有僵尸进程:"
echo "     ./cleanup_browsers.sh"
echo ""
echo "  2. 重启服务:"
echo "     systemctl restart jobpal"
echo ""
echo "  3. 监控执行情况:"
echo "     ./monitor_scrapers.sh"
echo ""
echo "  4. 查看实时日志:"
echo "     tail -f /var/log/jobpal/jobpal.log"
echo ""
echo "如需回滚，运行:"
echo "  cp app/services/scheduler.py.backup app/services/scheduler.py"
echo ""
