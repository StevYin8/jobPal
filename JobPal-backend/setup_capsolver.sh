#!/bin/bash

# CapSolver 快速设置脚本

echo "========================================="
echo "CapSolver 快速设置"
echo "========================================="
echo ""

# 检查是否已安装 capsolver-python
if ! python3 -c "import capsolver" 2>/dev/null; then
    echo "📦 安装 capsolver-python..."
    pip3 install capsolver-python
    echo "✅ 安装完成"
else
    echo "✅ capsolver-python 已安装"
fi

echo ""
echo "========================================="
echo "配置步骤"
echo "========================================="
echo ""
echo "1. 访问 https://www.capsolver.com/ 注册账号"
echo "2. 充值（最低 \$1，可解决 500-2000 次验证）"
echo "3. 在 Dashboard 获取 API Key"
echo "4. 将 API Key 添加到 .env 文件："
echo ""
echo "   CAPSOLVER_API_KEY=CAP-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
echo ""
echo "========================================="
echo "测试"
echo "========================================="
echo ""
echo "配置完成后，运行以下命令测试："
echo ""
echo "   python3 eleduck_capsolver_integration.py"
echo ""
echo "========================================="
echo ""

# 检查 .env 文件
if [ -f .env ]; then
    if grep -q "CAPSOLVER_API_KEY" .env; then
        echo "✅ .env 文件中已有 CAPSOLVER_API_KEY 配置"
    else
        echo "⚠️  .env 文件中未找到 CAPSOLVER_API_KEY"
        echo "请手动添加："
        echo ""
        echo "echo 'CAPSOLVER_API_KEY=CAP-your-api-key' >> .env"
        echo ""
    fi
else
    echo "⚠️  未找到 .env 文件"
    echo "请从 .env.example 复制："
    echo ""
    echo "cp .env.example .env"
    echo "然后编辑 .env 添加 CAPSOLVER_API_KEY"
    echo ""
fi
