#!/bin/bash
# 联系方式显示问题诊断脚本

echo "======================================"
echo "iOS 联系方式显示问题诊断"
echo "======================================"
echo ""

# 1. 检查后端数据库
echo "📊 步骤 1: 检查数据库中的联系方式数据..."
echo "--------------------------------------"
cd JobPal-backend
python check_contact_info.py
echo ""

# 2. 测试 API 接口
echo "🌐 步骤 2: 测试 API 接口..."
echo "--------------------------------------"
echo "获取最新的职位 ID..."

# 获取一个有联系方式的职位 ID
JOB_ID=$(python -c "
from sqlalchemy import create_engine, text
from app.config import settings
engine = create_engine(settings.DATABASE_URL)
with engine.connect() as conn:
    result = conn.execute(text('''
        SELECT id FROM jobs 
        WHERE is_active = 1 
        AND (contact_email IS NOT NULL OR contact_phone IS NOT NULL OR contact_wechat IS NOT NULL)
        ORDER BY id DESC 
        LIMIT 1
    '''))
    row = result.fetchone()
    print(row[0] if row else 0)
" 2>/dev/null)

if [ "$JOB_ID" != "0" ] && [ -n "$JOB_ID" ]; then
    echo "测试职位 ID: $JOB_ID"
    echo ""
    echo "API 响应（联系方式字段）："
    curl -s "http://120.55.96.42:8000/api/jobs/$JOB_ID" | python -m json.tool | grep -A 1 "contact_\|application_url\|company_address"
else
    echo "⚠️  数据库中没有找到有联系方式的职位"
    echo "建议运行: cd JobPal-backend && python reparse_all_jds.py"
fi

echo ""
echo "======================================"
echo "诊断完成"
echo "======================================"
echo ""
echo "📖 查看完整修复指南："
echo "   cat IOS_CONTACT_INFO_FIX_GUIDE.md"
echo ""
echo "🔧 如果数据库中没有联系方式，运行："
echo "   cd JobPal-backend && python reparse_all_jds.py"
echo ""
