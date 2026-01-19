# iOS 联系方式显示问题 - 快速总结

## 问题
iOS 端职位详情页面没有显示联系人、官网、公司地址等信息。

## 原因分析
经过代码检查，发现：
- ✅ iOS 模型定义正确（包含所有联系方式字段）
- ✅ 后端 API Schema 正确（返回所有联系方式字段）
- ✅ iOS 显示逻辑正确（有 contactSection 函数）

**问题根源**：数据库中的职位记录可能没有联系方式数据

## 快速诊断

运行诊断脚本：
```bash
./diagnose_contact_info.sh
```

或手动检查：
```bash
cd JobPal-backend
python check_contact_info.py
```

## 快速修复

如果数据库中没有联系方式数据，运行：
```bash
cd JobPal-backend
python reparse_all_jds.py
```

这会重新解析所有职位的 JD，提取联系方式信息。

## 已添加的调试功能

### 1. iOS 端调试日志
在 Xcode 控制台会看到：
- API 响应中的联系方式字段
- 解析后的职位详情数据
- `hasContactInfo` 状态

### 2. 后端数据检查脚本
`check_contact_info.py` 可以：
- 统计有联系方式的职位数量
- 显示各类联系方式的分布
- 列出有/无联系方式的职位示例

### 3. 一键诊断脚本
`diagnose_contact_info.sh` 会自动：
- 检查数据库数据
- 测试 API 接口
- 给出修复建议

## 验证修复

1. 运行 `check_contact_info.py` 确认有联系方式的职位数量
2. 在 iOS 应用中打开职位详情页面
3. 查看 Xcode 控制台日志
4. 确认页面显示联系方式区块

## 详细文档

查看完整的修复指南：
```bash
cat IOS_CONTACT_INFO_FIX_GUIDE.md
```

## 文件清单

### 修改的文件
- `JobPal-Ios/JobPal/Services/JobListingService.swift` - 添加 API 响应调试日志
- `JobPal-Ios/JobPal/Views/Explore/JobListingDetailView.swift` - 添加职位详情调试日志

### 新增的文件
- `JobPal-backend/check_contact_info.py` - 数据检查脚本
- `diagnose_contact_info.sh` - 一键诊断脚本
- `IOS_CONTACT_INFO_FIX_GUIDE.md` - 完整修复指南
- `CONTACT_INFO_DISPLAY_ANALYSIS.md` - 问题分析文档
- `IOS_CONTACT_INFO_SUMMARY.md` - 本文档
