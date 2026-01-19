#!/bin/bash

echo "=================================================="
echo "电鸭 Playwright 爬虫快速测试"
echo "=================================================="
echo ""

PYTHON="/Users/stev/PyCharmMiscProject/.venv/bin/python"

echo "选择测试:"
echo ""
echo "1. 快速测试（3次滚动，约15秒）"
echo "2. 标准测试（5次滚动，约25秒）"
echo "3. 完整测试（10次滚动，约50秒）"
echo "4. 单项测试"
echo "5. 保存到数据库"
echo ""

read -p "请选择 [1-5]: " choice

case $choice in
    1)
        echo ""
        echo "🚀 快速测试..."
        $PYTHON tests/scraper/test_eleduck_playwright.py --scrolls 3
        ;;
    2)
        echo ""
        echo "🚀 标准测试..."
        $PYTHON tests/scraper/test_eleduck_playwright.py --scrolls 5
        ;;
    3)
        echo ""
        echo "🚀 完整测试..."
        $PYTHON tests/scraper/test_eleduck_playwright.py --scrolls 10
        ;;
    4)
        echo ""
        echo "选择测试项:"
        echo "1. 基础抓取"
        echo "2. 数据质量"
        echo "3. 数据预览"
        echo "4. 性能测试"
        echo "5. 数据库保存"
        read -p "请选择 [1-5]: " test_choice
        
        case $test_choice in
            1) TEST="basic" ;;
            2) TEST="quality" ;;
            3) TEST="preview" ;;
            4) TEST="performance" ;;
            5) TEST="database" ;;
            *) echo "无效选择"; exit 1 ;;
        esac
        
        $PYTHON tests/scraper/test_eleduck_playwright.py --test $TEST --scrolls 5
        ;;
    5)
        echo ""
        echo "⚠️  将保存到数据库"
        read -p "确认继续? [y/N]: " confirm
        if [ "$confirm" = "y" ]; then
            $PYTHON tests/scraper/test_eleduck_playwright.py --scrolls 5 --save
        else
            echo "已取消"
        fi
        ;;
    *)
        echo "无效选择"
        exit 1
        ;;
esac

echo ""
echo "✅ 测试完成！"
