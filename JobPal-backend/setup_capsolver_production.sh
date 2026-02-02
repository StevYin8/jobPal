#!/bin/bash

# 线上环境 CapSolver 配置脚本
# 使用方法：在服务器上运行此脚本

echo "========================================="
echo "线上环境 CapSolver 配置"
echo "========================================="
echo ""

# 检查是否在正确的目录
if [ ! -f "requirements.txt" ]; then
    echo "❌ 错误：请在 JobPal-backend 目录下运行此脚本"
    exit 1
fi

# 检查 .env 文件
if [ ! -f ".env" ]; then
    echo "❌ 错误：未找到 .env 文件"
    echo "请先创建 .env 文件"
    exit 1
fi

echo "请输入你的 CapSolver API Key (格式: CAP-xxxxxxxx...):"
read -r CAPSOLVER_KEY

if [ -z "$CAPSOLVER_KEY" ]; then
    echo "❌ API Key 不能为空"
    exit 1
fi

# 检查是否已存在配置
if grep -q "CAPSOLVER_API_KEY" .env; then
    echo "⚠️  .env 中已存在 CAPSOLVER_API_KEY 配置"
    echo "是否覆盖? (y/n)"
    read -r CONFIRM
    if [ "$CONFIRM" != "y" ]; then
        echo "取消配置"
        exit 0
    fi
    # 删除旧配置
    sed -i '/CAPSOLVER_API_KEY/d' .env
fi

# 添加新配置
echo "" >> .env
echo "# CapSolver API Key (for Cloudflare challenge solving)" >> .env
echo "CAPSOLVER_API_KEY=$CAPSOLVER_KEY" >> .env

echo ""
echo "✅ 配置成功！"
echo ""
echo "========================================="
echo "下一步"
echo "========================================="
echo ""
echo "1. 重启服务："
echo "   supervisorctl restart jobpal"
echo ""
echo "2. 查看日志："
echo "   tail -f /var/log/jobpal/jobpal.log"
echo ""
echo "3. 测试电鸭爬虫："
echo "   cd /var/www/jobpal-backend"
echo "   source venv/bin/activate"
echo "   python3 tests/scraper/test_eleduck_playwright.py"
echo ""
