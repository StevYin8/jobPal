#!/bin/bash

# 本地环境 CapSolver 配置脚本

echo "========================================="
echo "本地环境 CapSolver 配置"
echo "========================================="
echo ""

# 检查是否在正确的目录
if [ ! -f ".env" ]; then
    echo "❌ 错误：未找到 .env 文件"
    echo "请在 JobPal-backend 目录下运行此脚本"
    exit 1
fi

echo "请输入你的 CapSolver API Key (格式: CAP-xxxxxxxx...):"
echo "（如果还没有，访问 https://www.capsolver.com/ 注册获取）"
read -r CAPSOLVER_KEY

if [ -z "$CAPSOLVER_KEY" ]; then
    echo "❌ API Key 不能为空"
    exit 1
fi

# 检查是否已存在配置
if grep -q "CAPSOLVER_API_KEY" .env; then
    echo ""
    echo "⚠️  .env 中已存在 CAPSOLVER_API_KEY 配置"
    echo "当前值: $(grep CAPSOLVER_API_KEY .env | cut -d'=' -f2 | cut -c1-15)..."
    echo ""
    echo "是否覆盖? (y/n)"
    read -r CONFIRM
    if [ "$CONFIRM" != "y" ]; then
        echo "取消配置"
        exit 0
    fi
    # 删除旧配置
    sed -i.bak '/CAPSOLVER_API_KEY/d' .env
    rm -f .env.bak
fi

# 添加新配置
echo "" >> .env
echo "# CapSolver API Key (for Cloudflare challenge solving)" >> .env
echo "CAPSOLVER_API_KEY=$CAPSOLVER_KEY" >> .env

echo ""
echo "✅ 配置成功！"
echo ""
echo "========================================="
echo "下一步：测试"
echo "========================================="
echo ""
echo "运行以下命令测试："
echo "  python3 test_eleduck_with_capsolver.py"
echo ""
echo "或运行完整测试："
echo "  python3 tests/scraper/test_scheduled_tasks.py"
echo "  选择 2: 测试电鸭定时任务"
echo ""
