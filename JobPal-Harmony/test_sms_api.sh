#!/bin/bash

# 验证码API测试脚本

API_BASE="http://120.55.96.42:8000/api"
PHONE="13800000000"

echo "========================================="
echo "验证码API测试"
echo "========================================="
echo ""

# 测试1: 检查后端健康状态
echo "1. 测试后端健康状态..."
curl -s -w "\nHTTP状态码: %{http_code}\n" http://120.55.96.42:8000/health || echo "❌ 无法连接到后端服务器"
echo ""

# 测试2: 发送验证码
echo "2. 测试发送验证码接口..."
echo "请求: POST ${API_BASE}/auth/send-code"
echo "参数: {\"phone\":\"${PHONE}\"}"
echo ""

response=$(curl -s -w "\nHTTP状态码: %{http_code}" \
  -X POST "${API_BASE}/auth/send-code" \
  -H "Content-Type: application/json" \
  -d "{\"phone\":\"${PHONE}\"}")

echo "$response"
echo ""

# 解析响应
if echo "$response" | grep -q "HTTP状态码: 200"; then
    echo "✅ 请求成功"
    if echo "$response" | grep -q "\"success\":true"; then
        echo "✅ 验证码发送成功"
    else
        echo "❌ 验证码发送失败"
        echo "响应内容:"
        echo "$response" | grep -v "HTTP状态码"
    fi
elif echo "$response" | grep -q "HTTP状态码: 429"; then
    echo "⚠️  请求过于频繁，请稍后再试"
elif echo "$response" | grep -q "HTTP状态码: 500"; then
    echo "❌ 服务器内部错误"
    echo "响应内容:"
    echo "$response" | grep -v "HTTP状态码"
else
    echo "❌ 请求失败"
    echo "响应内容:"
    echo "$response"
fi

echo ""
echo "========================================="
echo "测试完成"
echo "========================================="
echo ""
echo "如果测试失败，请检查："
echo "1. 后端服务是否正常运行"
echo "2. 网络连接是否正常"
echo "3. 阿里云短信服务配置是否正确"
echo "4. 查看后端日志获取详细错误信息"
