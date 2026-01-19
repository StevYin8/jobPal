#!/bin/bash
# 运行数据库迁移脚本

echo "======================================"
echo "运行数据库迁移"
echo "======================================"
echo ""

cd "$(dirname "$0")"

# 检查当前迁移状态
echo "📊 当前迁移状态："
echo "--------------------------------------"
alembic current
echo ""

# 显示待执行的迁移
echo "📋 待执行的迁移："
echo "--------------------------------------"
alembic history --verbose | head -20
echo ""

# 运行迁移
echo "🚀 执行迁移到最新版本..."
echo "--------------------------------------"
alembic upgrade head

if [ $? -eq 0 ]; then
    echo ""
    echo "✅ 迁移成功完成！"
    echo ""
    echo "📊 当前迁移状态："
    alembic current
else
    echo ""
    echo "❌ 迁移失败！"
    echo ""
    echo "请检查错误信息并修复问题"
    exit 1
fi

echo ""
echo "======================================"
echo "迁移完成"
echo "======================================"
