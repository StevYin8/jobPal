---
name: JobPal 蓝色出发站
description: 面向应届生与 0～5 年求职者的清爽蓝色求职体验
colors:
  primary: "#0075db"
  primary-pressed: "#005db5"
  brand-blue: "#149bff"
  sky: "#dcf2ff"
  butter: "#fff0aa"
  lilac: "#eee2ff"
  bg: "#f8fbff"
  panel: "#fff"
  text: "#152039"
  muted: "#59677d"
  line: "#dae5ef"
  soft: "#edf6ff"
typography:
  display:
    fontFamily: '-apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif'
    fontSize: "clamp(34px, 4.4vw, 62px)"
    fontWeight: 850
    lineHeight: 1.2
    letterSpacing: "-.025em"
  headline:
    fontFamily: '-apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif'
    fontSize: "clamp(28px, 3.3vw, 42px)"
    letterSpacing: "-.025em"
  title:
    fontFamily: '-apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif'
    fontSize: "20px"
    lineHeight: 1.35
    letterSpacing: "0"
  body:
    fontFamily: '-apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif'
    lineHeight: 1.6
  label:
    fontFamily: '-apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif'
    fontSize: "13px"
    lineHeight: 1.45
rounded:
  field: "12px"
  card: "16px"
  dialog: "20px"
  login: "24px"
  pill: "999px"
spacing:
  tight: "8px"
  compact: "12px"
  regular: "16px"
  roomy: "24px"
  section: "36px"
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.panel}"
    rounded: "{rounded.pill}"
    padding: "0 20px"
  button-primary-hover:
    backgroundColor: "{colors.primary-pressed}"
  button-secondary:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.text}"
    rounded: "{rounded.pill}"
    padding: "0 12px"
  login-input:
    backgroundColor: "{colors.bg}"
    textColor: "{colors.text}"
    rounded: "{rounded.field}"
    padding: "0 12px"
    height: "48px"
  job-card:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.text}"
    rounded: "{rounded.card}"
    padding: "22px"
  tag:
    rounded: "{rounded.pill}"
    padding: "2px 8px"
  nav-link:
    rounded: "{rounded.pill}"
    padding: "10px 12px"
---

## Overview

**Creative North Star: "蓝色出发站"**

JobPal 用清爽的蓝色、明亮留白与原创 JoJo 小蓝鸟，陪伴应届生及 0～5 年工作经验的求职者发现机会、准备材料并推进下一步。表达轻松友善，职位信息与行动保持清晰，避免沉重的后台管理视觉。

蓝色负责品牌与主要行动，黄色和紫色以少量标签、贴纸和任务提示出现。公开首页可以更有表情；个人求职页面延续同一品牌层，以易扫描的内容和稳定的控件为主。记忆页延续浅蓝平面与中心 JoJo，表单填写时收起悬浮入口，手机日历以蓝色圆形日期标识今天。

**Key Characteristics:**
- 明亮蓝白底色与低密度的黄紫点缀。
- 平面卡片、细边框和圆角胶囊行动。
- JoJo 在欢迎、搜索、思考与空状态中提供陪伴。

记录依据：`JobPal-backend/app/web/assets/blue-departure.css` 及 `jobs.html`、`login.html` 的本地代码。两页在内联基础样式之后载入品牌 CSS，因此以覆盖后的组合样式为准。本文记录用户已批准并在本地实施的 Web B；不代表已部署或完成线上验证。iOS 3 仅记录在 `JobPal-Ios/DESIGN.md`，不表示 iOS 界面已实施。旧样式中未被覆盖的局部值仍存在，不应据此宣称全站已完全统一。配套 `.impeccable/design.json` 的八阶 OKLCH 色条仅为面板展示而派生，不是已实施的新颜色 token；组件片段为抽取后的独立预览，实际交互以页面代码为准。

## Colors

Primary：`primary` 用于主要按钮、发送与输入光标，`primary-pressed` 用于悬停和按下；`brand-blue` 用于 AI 用量进度，`sky` 提供浅蓝品牌底色。

Secondary / Tertiary：`butter` 与 `lilac` 用于话题、职业贴纸与少量任务底色，不承担主要行动。职位标签另有代码内的蓝、紫、黄三组底色与深色文字，保持轻量。

Neutral：`bg` 是页面底色，`panel` 是白色内容面；`text`、`muted` 划分主次文本，`line` 承担分隔和边界，`soft` 提供温和背景。

**The Blue Action Rule.** 主要行动保持蓝色；黄紫色提供分类和陪伴，避免与主要行动争夺注意力。

成功、错误与警告颜色仍取各页面已有语义样式；`jobs.html` 和 `login.html` 的语义色值尚未统一，本文不虚构全站统一状态 token。

## Typography

使用系统无衬线字体栈，中文依赖苹方、微软雅黑等系统回退，不额外载入展示字体。首页大标题使用 `display`，个人页面大标题使用 `headline`，职位标题使用 `title`，元信息使用 `label`。正文保留较舒适的行高；其字号按页面既有基础样式继承，未提取不存在的全局字号 token。

首页标题在窄屏改用 `clamp(30px, 6vw, 44px)`；职位标题由桌面（20px）缩至窄屏（18px）。首页职位标题桌面为（21px），搜索详情标题为（25px）。薪资使用蓝色、粗体及等宽数字，支持快速比较。标题允许平衡换行，长正文保持自然阅读顺序。

## Layout

顶部导航容器最大（1280px），主体最大（1240px），桌面两侧合计预留（48px）。首页内容采用分类栏（184px）与主栏，间距（36px）；搜索结果与详情采用双栏，间距（24px）。这些是对应页面的布局事实，不是所有新页面必须套用的模板。

品牌 CSS 的断点为（1100px）和（800px）。前者压缩导航、贴纸与分类栏；后者将导航移至第二行横向滚动，主体两侧各留（16px），首页分类变成横向胶囊，搜索内容改成单栏。首页大搜索框从桌面胶囊变为两行圆角框；个人页面部分布局转为单栏。登录页已有（420px）断点，使验证码操作单列。

AI 页面在窄屏默认收起历史侧栏，打开后覆盖在内容区；输入和悬浮聊天面板使用动态视口与安全区约束。不要将桌面密度直接缩小后挤入手机。

## Elevation & Depth

新品牌层以浅色分区、白色内容面和细边框表达层次，取消主要卡片、按钮、搜索框及 AI 容器的默认阴影。JoJo 悬浮聊天面板保留柔和投影（`0 16px 48px #173e6826`）；弹窗遮罩保留背景模糊（4px）。历史局部规则仍可能保留各自状态阴影。

**The Flat Content Rule.** 常规职位与个人内容面保持平面，优先用边框、底色和间距区分层级；浮层才使用明确的悬浮深度。

## Shapes

内容卡片采用 `card` 圆角；弹窗与聊天输入采用 `dialog`；独立登录容器采用 `login`。按钮、导航、标签采用 `pill`，登录输入采用 `field`。保留细边框；搜索框桌面采用深色双像素轮廓，窄屏改为更适合多行的圆角矩形。首页少量职业贴纸倾斜摆放，保持原创轻快的表达，不延伸为所有内容卡片的装饰。

## Components

### Buttons

主要按钮为蓝底白字胶囊，通用最小高度（44px），常规左右内边距（20px）。首页搜索按钮高（52px），独立登录提交按钮最小高度（48px）。次要按钮为白底、细边框、深色文字。按钮及主要行动采用背景、边框和位移过渡（160ms ease），可用按钮按下缩至（.98）；禁用状态沿用页面基础规则。

### Inputs / Fields

独立登录字段高（48px），采用浅页面底、细边框与 `field` 圆角。基础登录字段聚焦仍使用蓝边框、轻蓝光晕和白底；品牌层为按钮、链接和字段提供可见焦点描边（3px）与外偏移（4px），首页搜索输入改为向内偏移。保持标签、状态提示和键盘访问；共享焦点规则不代表所有旧选择器已完成无障碍审计。

### Navigation

白色固定顶部导航使用深灰文字、粗体及胶囊选中态；悬停或当前项为浅蓝背景（`#e6f4ff`）与深蓝文字（`#0757a1`）。不再使用底部选中短线。窄屏使用第二行横向滚动，保留原有真实路由与功能入口。

### Chips / Tags

元信息标签采用小尺寸胶囊，最小高度（24px），内边距见 `tag`。三组底色按代码顺序循环为蓝（`#e4f3ff` / `#175a8b`）、紫（`#f0e8ff` / `#654488`）、黄（`#fff2bd` / `#705714`）。首页话题胶囊使用 `butter`、`lilac` 与白色，不据此推断业务语义映射。

### Cards / Containers

职位卡片为白色细边框、`card` 圆角，搜索卡内边距见 `job-card`，首页职位卡为（24px）。悬停改变边框，选中搜索卡为浅蓝底（`#f1f9ff`）与蓝色边框（`#6ab8f5`），取消旧左侧强调短线。个人面板、收藏、会员和企业容器延续相同的圆角边界语言，具体结构由现有功能决定。

### JoJo Companion

原创小蓝鸟素材在 `JobPal-backend/app/web/assets/jojo/`，页面经 `/web-assets/jojo/` 引用 `jojo-welcome.png`、`jojo-search.png`、`jojo-thinking.png` 与 `jojo-rest.png`。分别用于欢迎、搜索提示、AI 思考和无内容陪伴；不要用第三方角色代替。装饰图片使用空替代文本，承担内容说明的欢迎图保留具体替代文本。首页、账号、职业档案、简历编辑器和日历页面隐藏浮动聊天入口，顶栏仍保留 JoJo AI 入口；其他页面在输入框、文本域或选择器聚焦时暂时隐藏浮动入口，避免遮挡输入。

空结果提供清除筛选等下一步；加载失败提供重试与搜索入口。文案遵循现有状态和数据，不将示意职位、数量或人物写成事实。系统减少动态效果偏好下，品牌 CSS 关闭动画和过渡；企业展示轨道不自动滚动。

### Memory / AI Context

记忆页以浅蓝平面（`#edf7ff`）承载节点，移除场景背景伪元素与投影；中心使用思考中的 JoJo 小蓝鸟，侧栏、统计和详情保持白底细边框，无投影。记忆详情和 AI 上下文的可见辅助标签使用中文，既有快捷任务的英文眉题保持隐藏。此处记录显示文案和视觉实现，不推断记忆检索或 AI 行为已经过功能验证。

### Calendar

手机断点下隐藏“今天”文字胶囊，以日期数字的蓝底白字圆形标识（24px）表达今天；日期标题居中。日历单元的 `aria-label` 含完整年月日，并按状态补充今天和面试数量。代码中的日期标签不等同于已完成屏幕阅读器实测。

## Do's and Don'ts

### Do:
- **Do** 用蓝色承担主要行动，用浅蓝和白色形成明亮阅读层次。
- **Do** 将黄紫色限制在少量标签、贴纸与任务提示中。
- **Do** 使用原创 JoJo 小蓝鸟陪伴真实状态，并保留可继续操作的入口。
- **Do** 在窄屏重排内容、保留可见焦点和减少动态效果支持。

### Don't:
- **Don't** 把页面改回深色、绿色或厚重后台工作台风格。
- **Don't** 为普通卡片叠加大面积阴影或让装饰遮挡职位信息。
- **Don't** 用概念图或本地代码记录宣称线上发布、真实用户数据或 iOS 已完成。
