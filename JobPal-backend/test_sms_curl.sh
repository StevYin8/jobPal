#!/bin/bash

# 测试短信认证服务 API

echo "测试阿里云短信认证服务"
echo "端点: https://dypnsapi.aliyuncs.com/"
echo ""

# 简单测试 - 看看端点是否可达
echo "1. 测试端点连通性..."
curl -v "https://dypnsapi.aliyuncs.com/" 2>&1 | head -20

echo ""
echo "2. 测试发送验证码 API（会失败，因为没有签名）..."
curl -X GET "https://dypnsapi.aliyuncs.com/?Action=SendSmsVerifyCode&PhoneNumber=13800138000" 2>&1 | head -10
