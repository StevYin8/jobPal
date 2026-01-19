#!/bin/bash
# 验证修复脚本

echo "=========================================="
echo "V2EX 爬虫修复验证"
echo "=========================================="
echo ""

# 1. 清理缓存
echo "【1】清理 Python 缓存..."
find . -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null
find . -type f -name "*.pyc" -delete 2>/dev/null
echo "✅ 缓存已清理"
echo ""

# 2. 检查 MySQL
echo "【2】检查 MySQL 状态..."
if pgrep -x "mysqld" > /dev/null; then
    echo "✅ MySQL 正在运行"
else
    echo "❌ MySQL 未运行"
    echo "   请启动 MySQL:"
    echo "   brew services start mysql"
    echo "   或"
    echo "   mysql.server start"
    exit 1
fi
echo ""

# 3. 检查修复
echo "【3】检查代码修复..."
if grep -q "verify=False" app/services/scraper/sources/v2ex.py; then
    echo "✅ SSL 验证已禁用 (verify=False)"
else
    echo "❌ 未找到 verify=False"
    exit 1
fi

if grep -q "json.dumps(\[job_data\['city'\]\]" app/services/scraper/sources/v2ex.py; then
    echo "✅ City 字段转换已修复"
else
    echo "❌ City 字段转换未修复"
    exit 1
fi
echo ""

echo "=========================================="
echo "✅ 所有检查通过!"
echo "=========================================="
echo ""
echo "现在可以运行测试:"
echo "  python tests/test_scraper.py"
echo ""
echo "建议先用选项 8 测试小规模爬取（2-3页）"
echo "确认无误后再用选项 12 爬取完整数据"
echo ""
