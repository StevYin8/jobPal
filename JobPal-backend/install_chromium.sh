#!/bin/bash

echo "================================================"
echo "安装 Playwright Chromium 浏览器"
echo "================================================"
echo ""

# 检查虚拟环境
if [ -z "$VIRTUAL_ENV" ]; then
    echo "⚠️  未检测到虚拟环境"
    echo ""
    echo "请选择安装方式:"
    echo "1. 使用项目虚拟环境 (/Users/stev/PyCharmMiscProject/.venv)"
    echo "2. 使用当前 Python 环境"
    echo ""
    read -p "请选择 (1/2): " choice
    
    if [ "$choice" = "1" ]; then
        PYTHON_CMD="/Users/stev/PyCharmMiscProject/.venv/bin/python"
        PLAYWRIGHT_CMD="/Users/stev/PyCharmMiscProject/.venv/bin/playwright"
    else
        PYTHON_CMD="python3"
        PLAYWRIGHT_CMD="playwright"
    fi
else
    echo "✅ 检测到虚拟环境: $VIRTUAL_ENV"
    PYTHON_CMD="python"
    PLAYWRIGHT_CMD="playwright"
fi

echo ""
echo "正在检查 Playwright..."

# 检查 Playwright 是否安装
if ! $PYTHON_CMD -c "import playwright" 2>/dev/null; then
    echo "❌ Playwright 未安装"
    echo ""
    read -p "是否安装 Playwright? (y/n): " install_pw
    if [ "$install_pw" = "y" ]; then
        echo "正在安装 Playwright..."
        pip install playwright
    else
        echo "取消安装"
        exit 1
    fi
fi

echo "✅ Playwright 已安装"
echo ""
echo "正在安装 Chromium 浏览器..."
echo "这可能需要几分钟时间，请耐心等待..."
echo ""

# 安装 Chromium
$PLAYWRIGHT_CMD install chromium

if [ $? -eq 0 ]; then
    echo ""
    echo "================================================"
    echo "✅ 安装成功！"
    echo "================================================"
    echo ""
    echo "现在可以运行测试:"
    echo "  python tests/scraper/test_eleduck_playwright.py"
    echo ""
    echo "或快速测试:"
    echo "  python quick_test_eleduck_playwright.py"
    echo ""
else
    echo ""
    echo "================================================"
    echo "❌ 安装失败"
    echo "================================================"
    echo ""
    echo "请查看错误信息，或参考 INSTALL_PLAYWRIGHT.md"
    echo ""
    exit 1
fi
