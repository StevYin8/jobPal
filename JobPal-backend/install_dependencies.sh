#!/bin/bash
# 安装缺失的依赖

echo "=========================================="
echo "安装 JobPal Backend 依赖"
echo "=========================================="
echo ""

cd "$(dirname "$0")"

# 检查是否在虚拟环境中
if [ -z "$VIRTUAL_ENV" ]; then
    echo "⚠️  未检测到虚拟环境"
    echo ""
    echo "请先激活虚拟环境："
    echo "  source venv/bin/activate"
    echo ""
    echo "或者创建新的虚拟环境："
    echo "  python3 -m venv venv"
    echo "  source venv/bin/activate"
    echo ""
    exit 1
fi

echo "✅ 虚拟环境: $VIRTUAL_ENV"
echo ""

echo "📦 安装依赖..."
pip install -r requirements.txt

echo ""
echo "=========================================="
echo "✅ 依赖安装完成"
echo "=========================================="
echo ""
echo "现在可以运行测试了："
echo "  python -m tests.test_scraper 17"
echo "  或"
echo "  ./test_scheduler_now.sh"
