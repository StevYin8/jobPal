#!/bin/bash
# 快速测试定时任务

echo "=========================================="
echo "测试定时任务立即运行"
echo "=========================================="
echo ""

cd "$(dirname "$0")"

# 检查是否在虚拟环境中
if [ -z "$VIRTUAL_ENV" ]; then
    if [ -d "venv" ]; then
        echo "激活虚拟环境..."
        source venv/bin/activate
    fi
fi

echo "运行定时任务测试..."
echo ""

python -m tests.test_scraper 17

echo ""
echo "=========================================="
echo "测试完成"
echo "=========================================="
