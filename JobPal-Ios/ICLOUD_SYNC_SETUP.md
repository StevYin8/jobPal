# iCloud 同步配置指南

本文档说明如何在 Xcode 中配置 iCloud 同步功能。

## 1. 配置 Signing & Capabilities

在 Xcode 中打开项目，选择 **JobPal** target，然后点击 **Signing & Capabilities** 标签。

### 1.1 添加 iCloud 功能

1. 点击 **+ Capability** 按钮
2. 搜索并添加 **iCloud**
3. 勾选以下选项：
   - ✅ **CloudKit**
4. 在 **Containers** 下点击 **+** 添加容器：
   - 容器标识符：`iCloud.com.jobpal.app`
   - ⚠️ 注意：此标识符需要与 `CloudKitSyncManager.swift` 中的 `containerIdentifier` 一致

### 1.2 添加后台模式

1. 点击 **+ Capability** 按钮
2. 搜索并添加 **Background Modes**
3. 勾选以下选项：
   - ✅ **Background fetch** - 后台数据获取
   - ✅ **Remote notifications** - 远程通知（用于 CloudKit 实时推送）

### 1.3 添加推送通知

1. 点击 **+ Capability** 按钮
2. 搜索并添加 **Push Notifications**

## 2. 配置 Info.plist

在 `Info.plist` 中添加以下配置：

```xml
<!-- 后台任务标识符 -->
<key>BGTaskSchedulerPermittedIdentifiers</key>
<array>
    <string>com.jobpal.app.sync</string>
</array>

<!-- iCloud 使用说明（可选，用于 App Store 审核） -->
<key>NSUbiquitousContainers</key>
<dict>
    <key>iCloud.com.jobpal.app</key>
    <dict>
        <key>NSUbiquitousContainerIsDocumentScopePublic</key>
        <false/>
        <key>NSUbiquitousContainerName</key>
        <string>JobPal</string>
        <key>NSUbiquitousContainerSupportedFolderLevels</key>
        <string>Any</string>
    </dict>
</dict>
```

## 3. CloudKit Dashboard 配置

访问 [CloudKit Dashboard](https://icloud.developer.apple.com/) 进行以下配置：

### 3.1 创建 Record Types

需要在 CloudKit Dashboard 中创建以下 Record Types：

#### Job
| 字段名 | 类型 |
|--------|------|
| companyName | String |
| position | String |
| status | String |
| salary | String |
| location | String |
| description | String |
| notes | String |
| contactPerson | String |
| contactEmail | String |
| contactPhone | String |
| isFavorite | Int64 |
| isPinned | Int64 |
| isArchived | Int64 |
| jobUrl | String |
| descriptionType | String |
| applicationDate | Date/Time |
| statusUpdatedAt | Date/Time |
| createdAt | Date/Time |
| interviewsJSON | String |
| descriptionImagePaths | String List |
| selectedResumeId | String |

#### Interview
| 字段名 | 类型 |
|--------|------|
| jobId | String |
| type | String |
| jobTitle | String |
| companyName | String |
| customTypeName | String |
| date | Date/Time |
| startTime | String |
| endTime | String |
| location | String |
| notes | String |
| status | String |
| result | String |
| feedback | String |
| isAddedToCalendar | Int64 |

#### Resume
| 字段名 | 类型 |
|--------|------|
| name | String |
| lastUpdated | Date/Time |
| fileType | String |
| fileSize | String |
| isDefault | Int64 |
| file | Asset |

#### ChatSession
| 字段名 | 类型 |
|--------|------|
| title | String |
| createdAt | Date/Time |
| updatedAt | Date/Time |
| personaType | String |
| messagesJSON | String |

#### MBTIResult
| 字段名 | 类型 |
|--------|------|
| type | String |
| eScore | Int64 |
| iScore | Int64 |
| sScore | Int64 |
| nScore | Int64 |
| tScore | Int64 |
| fScore | Int64 |
| jScore | Int64 |
| pScore | Int64 |
| testDate | Date/Time |

### 3.2 部署到生产环境

1. 在 Development 环境中测试完成后
2. 点击 **Deploy Schema to Production** 将 schema 部署到生产环境

## 4. 同步机制说明

### 4.1 实时同步
- 当用户修改数据时，自动上传到 CloudKit
- 通过 CloudKit 订阅机制，其他设备收到推送后自动拉取更新

### 4.2 后台同步
- iOS 系统智能调度后台刷新任务
- 最早每 15 分钟执行一次
- 实际频率由系统根据用户使用习惯决定

### 4.3 手动同步
- 用户可以在数据同步页面手动触发同步

## 5. 测试同步功能

### 5.1 在模拟器中测试
1. 确保在模拟器中登录 iCloud 账户
2. 打开应用，进入「数据同步」页面
3. 开启 iCloud 同步开关
4. 添加/修改/删除数据，观察控制台日志

### 5.2 在真机上测试
1. 在两台设备上安装应用
2. 使用同一 iCloud 账户登录
3. 在一台设备上修改数据
4. 观察另一台设备是否收到更新

## 6. 常见问题

### Q: 同步失败，提示 "iCloud 不可用"
A: 检查设备是否已登录 iCloud 账户，以及 iCloud Drive 是否已启用

### Q: 数据没有实时同步
A: 检查是否已正确配置 Push Notifications capability，以及 CloudKit 订阅是否成功

### Q: 后台同步不工作
A: 后台同步由系统调度，可能需要等待一段时间。确保 Background Modes 已正确配置

## 7. 费用说明

CloudKit 使用**私有数据库**，数据存储在用户自己的 iCloud 账户中：
- ✅ 对开发者完全免费
- ✅ 存储空间使用用户的 iCloud 配额
- ✅ 没有请求次数限制的额外费用
