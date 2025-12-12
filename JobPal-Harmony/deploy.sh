#!/bin/bash

# 快速编译并部署到模拟器的脚本

echo "🔨 编译中..."
/Applications/DevEco-Studio.app/Contents/tools/node/bin/node \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw.js \
  --mode project -p product=default assembleApp \
  --parallel --incremental --daemon 2>&1 | tail -5

if [ $? -eq 0 ]; then
  echo "✅ 编译成功"
  
  echo "📱 安装到模拟器..."
  /Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc \
    -t 127.0.0.1:5555 install \
    "/Users/stev/Desktop/Cursor/JobPal/JobPal-Harmony/entry/build/default/outputs/default/entry-default-unsigned.hap"
  
  echo "🚀 启动应用..."
  /Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc \
    -t 127.0.0.1:5555 shell aa start -a EntryAbility -b com.jobpal.harmony
  
  echo "✅ 部署完成"
else
  echo "❌ 编译失败"
  exit 1
fi
