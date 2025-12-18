# 求职活跃度评分规则对齐 iOS

## 修改说明

本次修改将鸿蒙版本的求职活跃度评分规则与 iOS 版本完全对齐，包括：

1. **评分规则说明按钮**：在求职活跃度卡片的标题旁边添加了信息图标按钮
2. **评分规则弹窗**：点击按钮后显示详细的评分规则说明
3. **评分算法简化**：移除了30天时间限制，统计所有职位数据（与iOS实际行为一致）

## 评分规则（与 iOS 一致）

### 计算周期
- 基于所有求职记录
- 满分 100 分

### 加分项
- **新增投递**：+10 分/个（最多计算 5 个）- 统计所有已申请的职位
- **收到回复**：+10 分/个（最多计算 3 个）- 统计有面试记录的职位
- **完成一次面试**：+20 分/次（最多计算 3 次）
- **成功录用**：+30 分/个
- **有多个职位记录**：+5 分（3个以上职位）

### 减分项
- **一周无操作**：-10 分（最近7天没有新增职位或面试）

### 评分等级
- **90+**：表现优秀！求职势头很好！
- **70-89**：继续保持，你已经很努力了！
- **40-69**：可以稍微加大投递量试试～
- **<40**：建议尝试新策略，提高活跃度！

## 技术实现

### 修改的文件
- `JobPal-Harmony/entry/src/main/ets/pages/Index.ets` - 首页的求职分析标签页（主要修改）
- `JobPal-Harmony/entry/src/main/ets/pages/analytics/AnalyticsPage.ets` - 独立的求职分析页面

### 主要变更

1. **添加状态变量**
```typescript
@State showScoreInfo: boolean = false; // 显示评分规则说明
```

2. **修改活跃度卡片**
- 在标题旁边添加了可点击的信息图标按钮（使用 `sys.symbol.info_circle`）
- 绑定 Sheet 弹窗显示评分规则

3. **新增组件**
- `ScoreInfoSheet()`：评分规则说明弹窗
- `ScoreRuleRow()`：评分规则行组件
- `ScoreLevelRow()`：评分等级行组件

4. **修复评分算法**
- 修复了日期判断逻辑，使用 `job.applicationDate || job.createdAt` 确保能正确获取日期
- 修复了"收到回复"的判断条件，增加了对面试记录的检查
- 确保所有日期相关的计算都能正确处理数据

### 评分算法对齐

鸿蒙版本的 `getActivityScore()` 方法已经简化并与实际使用场景对齐：

```typescript
// 新增投递 +10分/个 (最多计算5个)
// 统计所有已申请的职位（状态不是wishlist的）
const appliedJobs = this.jobs.filter(job => 
  job.status !== JobStatus.WISHLIST
).length;
score += Math.min(appliedJobs, 5) * 10;

// 收到回复 +10分/个 (最多计算3个)
// 有面试记录的职位
const repliedJobs = this.jobs.filter(job => 
  job.interviews && job.interviews.length > 0
).length;
score += Math.min(repliedJobs, 3) * 10;

// 完成面试 +20分/次 (最多计算3次)
const completedInterviews = this.allInterviews.filter(i => 
  i.status === 'completed'
).length;
score += Math.min(completedInterviews, 3) * 20;

// 成功录用 +30分/个
const offers = this.jobs.filter(job => 
  job.status === JobStatus.OFFER
).length;
score += offers * 30;

// 有多个职位记录 +5分（3个以上职位）
if (totalJobs >= 3) {
  score += 5;
}

// 无操作一周 -10分
if (!hasRecentJob && !hasRecentInterview && totalJobs > 0) {
  score -= 10;
}
```

### 关键修复点

1. **移除30天限制**：统计所有职位数据，不限制时间范围，更符合实际使用场景
2. **简化判断逻辑**：
   - 投递数 = 所有非wishlist状态的职位
   - 收到回复 = 有面试记录的职位
   - 完成面试 = 所有已完成的面试
3. **图标显示优化**：使用 Row 包裹 Image，确保点击区域足够大且图标居中显示
4. **连续投递简化**：改为判断是否有3个以上职位记录

## UI 展示

### 评分规则弹窗布局
1. **顶部标题栏**：显示"评分规则"和"关闭"按钮
2. **说明文字**：解释评分基于过去 30 天的求职行为
3. **加分项区域**：绿色背景，列出所有加分规则
4. **减分项区域**：红色背景，列出所有减分规则
5. **评分等级区域**：蓝色背景，列出不同分数段的评价

### 视觉风格
- 与 iOS 版本保持一致的配色方案
- 使用圆角卡片和半透明背景
- 清晰的层次结构和易读的排版

## 测试建议

1. 在首页的"数据"标签页中，点击求职活跃度卡片上的信息图标按钮，确认弹窗正常显示
2. 检查弹窗内容是否与 iOS 版本一致
3. 验证评分计算逻辑是否正确：
   - 6个投递（5个计分）= 50分
   - 3个有面试 = 30分
   - 1个完成面试 = 20分
   - 总分应该在 100 分左右
4. 测试不同分数段的颜色和描述是否正确显示
5. 检查环形进度条是否正确显示分数百分比

## 参考文件

- iOS 评分规则实现：`JobPal-Ios/JobPal/Views/Analytics/DashboardOverviewView.swift`
- iOS 评分计算逻辑：`JobPal-Ios/JobPal/Models/JobStat.swift`
