#!/bin/bash
# 快速部署修复

echo "📦 上传修复后的文件..."
scp JobPal-backend/app/schemas/auth.py root@120.55.96.42:/var/www/jobpal-backend/app/schemas/

echo "🔄 重启服务..."
ssh root@120.55.96.42 "supervisorctl restart jobpal && sleep 3 && supervisorctl status jobpal"

echo "🔍 检查端口..."
ssh root@120.55.96.42 "netstat -tlnp | grep 8000"

echo "✅ 测试 API..."
sleep 2
curl -s http://120.55.96.42:8000/api/health | jq . || curl -s http://120.55.96.42:8000/api/health

echo ""
echo "如果看到 {\"status\":\"healthy\"} 说明修复成功！"
