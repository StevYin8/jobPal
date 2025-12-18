#!/bin/bash

echo "======================================"
echo "清理 HarmonyOS 项目缓存"
echo "======================================"

# 进入项目目录
cd "$(dirname "$0")"

# 1. 清理 hvigor 缓存
echo "1. 清理 .hvigor 缓存..."
rm -rf .hvigor/cache
rm -rf .hvigor/outputs
echo "   ✓ .hvigor 缓存已清理"

# 2. 清理 build 目录
echo "2. 清理 build 目录..."
rm -rf build
rm -rf entry/build
echo "   ✓ build 目录已清理"

# 3. 清理 oh_modules
echo "3. 清理 oh_modules..."
rm -rf oh_modules
echo "   ✓ oh_modules 已清理"

echo ""
echo "======================================"
echo "清理完成！"
echo "======================================"
echo ""
echo "请在 DevEco Studio 中执行以下步骤："
echo "1. 点击 File > Invalidate Caches / Restart"
echo "2. 选择 'Invalidate and Restart'"
echo "3. 重启后，点击 Build > Rebuild Project"
echo "4. 重新运行应用"
echo ""
echo "或者在命令行执行："
echo "  hvigorw clean"
echo "  hvigorw assembleHap"
echo ""
