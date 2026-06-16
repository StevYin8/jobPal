const pptxgen = require("/Users/stev/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/pptxgenjs");
const fs = require("fs");
const path = require("path");

const pptx = new pptxgen();
pptx.layout = "LAYOUT_WIDE";
pptx.author = "JobPal";
pptx.company = "JobPal";
pptx.subject = "JobPal 商业计划书";
pptx.title = "JobPal 商业计划书";
pptx.lang = "zh-CN";
pptx.theme = {
  headFontFace: "PingFang SC",
  bodyFontFace: "PingFang SC",
  lang: "zh-CN"
};
pptx.defineLayout({ name: "WIDE", width: 13.333, height: 7.5 });
pptx.layout = "WIDE";
pptx.margin = 0;
pptx.defineSlideMaster({
  title: "MASTER",
  background: { color: "FBFAF7" },
  objects: [
    { line: { x: 0.56, y: 6.92, w: 12.2, h: 0, line: { color: "DED8CC", width: 0.5 } } },
    { text: { text: "JobPal Business Plan", options: { x: 0.64, y: 7.02, w: 2.6, h: 0.18, fontFace: "Avenir Next", fontSize: 7.5, color: "7E7568", margin: 0 } } },
  ],
  slideNumber: { x: 12.45, y: 7.02, color: "7E7568", fontFace: "Avenir Next", fontSize: 7.5 },
});

const C = {
  bg: "FBFAF7",
  ink: "1B1B18",
  muted: "706A5F",
  light: "A59A8A",
  rule: "D9D1C3",
  red: "C83D32",
  blue: "2563EB",
  green: "0E7C5B",
  gold: "C18A2B",
  navy: "182A3A",
  cream: "F3EFE5",
  white: "FFFFFF",
  paleRed: "F4D9D5",
  paleBlue: "DCE8FF",
  paleGreen: "DDF0E9",
  paleGold: "F7E8C5",
  dark: "121212",
};

function slide(title, kicker) {
  const s = pptx.addSlide("MASTER");
  s.background = { color: C.bg };
  if (kicker) {
    s.addText(kicker, { x: 0.66, y: 0.36, w: 2.9, h: 0.24, fontFace: "Avenir Next", fontSize: 8.5, bold: true, color: C.red, charSpace: 1.5, margin: 0 });
  }
  if (title) {
    s.addText(title, { x: 0.62, y: 0.62, w: 8.9, h: 0.52, fontFace: "PingFang SC", fontSize: 25, bold: true, color: C.ink, breakLine: false, margin: 0 });
  }
  return s;
}

function addSource(s, txt) {
  s.addText(txt, { x: 0.64, y: 6.68, w: 11.9, h: 0.18, fontSize: 6.5, color: "8A8276", margin: 0, breakLine: false, fit: "shrink" });
}

function textbox(s, txt, x, y, w, h, opts = {}) {
  s.addText(txt, {
    x, y, w, h,
    fontFace: opts.fontFace || "PingFang SC",
    fontSize: opts.size || 13,
    bold: !!opts.bold,
    color: opts.color || C.ink,
    margin: opts.margin ?? 0.04,
    valign: opts.valign || "top",
    breakLine: false,
    fit: opts.fit || "shrink",
    paraSpaceAfterPt: opts.paraSpaceAfterPt ?? 3,
    breakLine: false,
  });
}

function label(s, txt, x, y, w, color = C.red) {
  s.addText(txt, { x, y, w, h: 0.2, fontFace: "Avenir Next", fontSize: 8, bold: true, color, charSpace: 1.2, margin: 0, fit: "shrink" });
}

function pill(s, txt, x, y, w, color, fill) {
  s.addShape(pptx.ShapeType.roundRect, { x, y, w, h: 0.31, rectRadius: 0.08, fill: { color: fill }, line: { color: fill } });
  s.addText(txt, { x: x + 0.08, y: y + 0.065, w: w - 0.16, h: 0.15, fontSize: 8.5, bold: true, color, align: "center", margin: 0, fit: "shrink" });
}

function bulletList(s, items, x, y, w, h, opts = {}) {
  const runs = [];
  items.forEach((item) => {
    runs.push({ text: `• ${item}\n`, options: { bullet: false } });
  });
  s.addText(runs, {
    x, y, w, h,
    fontSize: opts.size || 12.5,
    color: opts.color || C.ink,
    margin: 0.02,
    fit: "shrink",
    paraSpaceAfterPt: opts.space ?? 3,
    breakLine: false,
  });
}

function metric(s, value, labelText, x, y, w, accent = C.red, note) {
  s.addText(value, { x, y, w, h: 0.62, fontFace: "Avenir Next", fontSize: 34, bold: true, color: accent, margin: 0, fit: "shrink" });
  s.addText(labelText, { x, y: y + 0.58, w, h: 0.32, fontSize: 10.5, bold: true, color: C.ink, margin: 0, fit: "shrink" });
  if (note) s.addText(note, { x, y: y + 0.92, w, h: 0.34, fontSize: 8.4, color: C.muted, margin: 0, fit: "shrink" });
}

function sectionLine(s, x, y, w, color = C.red) {
  s.addShape(pptx.ShapeType.rect, { x, y, w, h: 0.035, fill: { color }, line: { color } });
}

function card(s, x, y, w, h, fill, line = "E7DFD1") {
  s.addShape(pptx.ShapeType.roundRect, { x, y, w, h, rectRadius: 0.08, fill: { color: fill }, line: { color: line, width: 0.7 } });
}

function twoCol(s, leftTitle, leftItems, rightTitle, rightItems) {
  label(s, leftTitle, 0.74, 1.42, 3.7, C.red);
  bulletList(s, leftItems, 0.74, 1.76, 5.45, 4.7, { size: 12.4 });
  s.addShape(pptx.ShapeType.line, { x: 6.55, y: 1.35, w: 0, h: 5.2, line: { color: C.rule, width: 1 } });
  label(s, rightTitle, 7.05, 1.42, 3.7, C.blue);
  bulletList(s, rightItems, 7.05, 1.76, 5.45, 4.7, { size: 12.4 });
}

function addTinyHeader(s, txt) {
  s.addText(txt, { x: 10.2, y: 0.42, w: 2.2, h: 0.2, fontFace: "Avenir Next", fontSize: 8, color: C.light, align: "right", margin: 0, fit: "shrink" });
}

// 1 Cover
{
  const s = pptx.addSlide();
  s.background = { color: "16130F" };
  s.addShape(pptx.ShapeType.rect, { x: 0, y: 0, w: 13.333, h: 7.5, fill: { color: "16130F" }, line: { color: "16130F" } });
  s.addShape(pptx.ShapeType.rect, { x: 0, y: 0, w: 1.05, h: 7.5, fill: { color: C.red }, line: { color: C.red } });
  s.addText("JobPal", { x: 1.45, y: 0.7, w: 3, h: 0.5, fontFace: "Avenir Next", fontSize: 20, bold: true, color: "F7EFE1", margin: 0 });
  s.addText("AI 求职操作系统", { x: 1.45, y: 1.52, w: 8.4, h: 0.82, fontSize: 38, bold: true, color: "FFFFFF", margin: 0, fit: "shrink" });
  s.addText("从找岗位、改简历、投递跟进、面试准备到 Offer 决策，把碎片化求职变成可执行的闭环。", { x: 1.48, y: 2.48, w: 7.65, h: 0.62, fontSize: 16, color: "E8DDCB", margin: 0, fit: "shrink" });
  s.addShape(pptx.ShapeType.line, { x: 1.48, y: 3.52, w: 9.2, h: 0, line: { color: "6D6254", width: 1 } });
  metric(s, "1270万", "2026 届高校毕业生预计规模", 1.48, 4.05, 2.65, C.paleGold, "需求高峰和就业压力同时存在");
  metric(s, "183亿", "2024 中国网络招聘市场规模", 4.45, 4.05, 2.65, C.paleBlue, "艾瑞咨询测算");
  metric(s, "¥28/月", "现有 Pro 月度订阅", 7.43, 4.05, 2.55, C.paleGreen, "已具备会员商业化基础");
  s.addText("商业计划书 / 2026", { x: 1.48, y: 6.72, w: 3.5, h: 0.22, fontFace: "Avenir Next", fontSize: 9, color: "AFA28E", charSpace: 1.4, margin: 0 });
}

// 2 Executive summary
{
  const s = slide("一句话：JobPal 是年轻求职者的 AI 求职操作系统", "EXECUTIVE SUMMARY");
  addTinyHeader(s, "Detailed BP");
  s.addText("不是“再做一个招聘平台”，而是把求职者每天真正要完成的工作流串起来。", { x: 0.72, y: 1.28, w: 10.6, h: 0.35, fontSize: 15, color: C.muted, margin: 0 });
  const cols = [
    ["用户", "应届生、0-5 年经验跳槽者、转行者，以及考公/央国企等公共赛道求职者。"],
    ["场景", "岗位发现、JD 匹配、简历优化、投递管理、面试准备、节点提醒、Offer 决策。"],
    ["产品", "iOS + 后端 AI 服务 + 职位数据爬取/排序 + AI 对话卡片 + 数据看板。"],
    ["变现", "免费增值 + Pro 订阅/终身会员 + 兑换码渠道 + 未来 B2B2C 合作。"],
  ];
  cols.forEach((c, i) => {
    const x = 0.75 + (i % 2) * 6.05;
    const y = 2.0 + Math.floor(i / 2) * 1.82;
    s.addText(c[0], { x, y, w: 1.2, h: 0.25, fontSize: 14, bold: true, color: i % 2 ? C.blue : C.red, margin: 0 });
    s.addText(c[1], { x, y: y + 0.36, w: 5.1, h: 0.78, fontSize: 13.4, color: C.ink, margin: 0, fit: "shrink" });
    sectionLine(s, x, y + 1.33, 4.7, i % 2 ? C.blue : C.red);
  });
  s.addText("核心判断", { x: 0.75, y: 5.84, w: 1.4, h: 0.2, fontSize: 10, bold: true, color: C.red, margin: 0 });
  s.addText("AI 求职的入口不应停留在“问答”和“润色”，真正的价值来自持续记忆用户画像、理解求职阶段、把建议转成可点击的下一步动作。JobPal 已经具备这个闭环的雏形。", { x: 2.05, y: 5.76, w: 10.2, h: 0.5, fontSize: 12.2, color: C.ink, margin: 0, fit: "shrink" });
}

// 3 Problem
{
  const s = slide("求职不是缺一个入口，而是缺一个能持续推进的系统", "PROBLEM");
  s.addText("用户今天的真实工作流被拆散在招聘 App、微信、日历、备忘录、简历文件、AI 聊天窗口和表格里。", { x: 0.74, y: 1.25, w: 10.6, h: 0.34, fontSize: 14.5, color: C.muted, margin: 0 });
  const steps = [
    ["找岗位", "多平台刷信息，重复、过期、低匹配岗位很多。"],
    ["判断匹配", "不知道 JD 要什么，也不知道自己差在哪里。"],
    ["改简历", "简历优化常停留在改句子，缺少岗位上下文。"],
    ["投递跟进", "状态散落，面试节点、结果等待和补投节奏失控。"],
    ["面试决策", "准备、复盘、Offer 比较缺少结构化依据。"],
  ];
  steps.forEach((st, i) => {
    const x = 0.82 + i * 2.43;
    const y = 2.18 + (i % 2) * 0.42;
    s.addShape(pptx.ShapeType.ellipse, { x, y, w: 0.54, h: 0.54, fill: { color: i % 2 ? C.blue : C.red }, line: { color: i % 2 ? C.blue : C.red } });
    s.addText(String(i + 1), { x: x + 0.18, y: y + 0.13, w: 0.18, h: 0.14, fontFace: "Avenir Next", fontSize: 10, bold: true, color: C.white, margin: 0 });
    if (i < 4) s.addShape(pptx.ShapeType.line, { x: x + 0.62, y: y + 0.27, w: 1.64, h: 0, line: { color: C.rule, width: 1.4 } });
    s.addText(st[0], { x: x - 0.22, y: y + 0.78, w: 1.15, h: 0.22, fontSize: 11.5, bold: true, color: C.ink, align: "center", margin: 0, fit: "shrink" });
    s.addText(st[1], { x: x - 0.55, y: y + 1.14, w: 1.8, h: 0.72, fontSize: 8.8, color: C.muted, align: "center", margin: 0, fit: "shrink" });
  });
  s.addText("结果：用户投得越多，管理成本越高；问 AI 越多，信息越散。", { x: 1.5, y: 5.72, w: 10.1, h: 0.42, fontSize: 21, bold: true, color: C.ink, align: "center", margin: 0, fit: "shrink" });
}

// 4 Target customers
{
  const s = slide("目标客户：从高焦虑、高频决策、高付费意愿的人群切入", "CUSTOMERS");
  const segments = [
    ["应届生 / 校招", "毕业季求职集中爆发，简历、岗位筛选、笔面试准备同时发生。", "强需求：第一份工作、第一版简历、第一次系统化投递。"],
    ["0-5 年经验跳槽者", "目标更明确，但岗位筛选、薪资判断、面试复盘和 Offer 比较更复杂。", "强需求：效率、确定性、机会质量。"],
    ["转行 / 复合背景用户", "需要把过往经历重新包装为目标岗位可理解的能力证据。", "强需求：职业画像、简历重构、JD 缺口分析。"],
    ["公共赛道用户", "考公、事业单位、银行、央国企流程更长，节点错过成本高。", "强需求：机会收集、时间线、报名/考试节点管理。"],
  ];
  segments.forEach((seg, i) => {
    const y = 1.48 + i * 1.15;
    s.addText(seg[0], { x: 0.82, y, w: 2.0, h: 0.24, fontSize: 12.5, bold: true, color: [C.red, C.blue, C.green, C.gold][i], margin: 0, fit: "shrink" });
    s.addText(seg[1], { x: 3.05, y, w: 4.65, h: 0.36, fontSize: 11.2, color: C.ink, margin: 0, fit: "shrink" });
    s.addText(seg[2], { x: 8.05, y, w: 4.35, h: 0.36, fontSize: 11.2, color: C.muted, margin: 0, fit: "shrink" });
    sectionLine(s, 0.82, y + 0.72, 11.55, C.rule);
  });
  s.addText("建议的优先级", { x: 0.82, y: 6.1, w: 1.6, h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  s.addText("先打透“应届生 + 公共赛道 + 年轻跳槽者”三个高频场景，再扩展到长期职业管理。", { x: 2.15, y: 6.04, w: 8.9, h: 0.28, fontSize: 12.2, color: C.ink, margin: 0 });
}

// 5 Market
{
  const s = slide("市场机会：青年就业压力 + 在线招聘成熟 + AI 工具重构工作流", "MARKET");
  metric(s, "1270万", "2026 届高校毕业生预计规模", 0.82, 1.52, 2.4, C.red, "每年都有毕业季增量需求");
  metric(s, "16.9%", "2026 年 3 月 16-24 岁失业率", 3.7, 1.52, 2.55, C.blue, "不含在校生口径");
  metric(s, "183亿", "2024 中国网络招聘行业规模", 6.73, 1.52, 2.7, C.green, "艾瑞咨询测算");
  metric(s, "0.59万亿", "2028 中国招聘服务市场预测", 9.85, 1.52, 2.75, C.gold, "沙利文/国信证券口径");
  s.addShape(pptx.ShapeType.line, { x: 0.82, y: 4.03, w: 11.4, h: 0, line: { color: C.rule, width: 1 } });
  s.addText("可进入市场分层", { x: 0.82, y: 4.45, w: 2.0, h: 0.22, fontSize: 11, bold: true, color: C.red, margin: 0 });
  bulletList(s, [
    "TAM：招聘服务、在线招聘、职业服务、AI 工具共同组成的大市场。",
    "SAM：以应届生、年轻白领、考公/央国企用户为核心的个人求职效率市场。",
    "SOM：先以 iOS 个人订阅切入，在毕业季和公共赛道节点获取高意向用户。"
  ], 0.82, 4.86, 7.15, 1.12, { size: 12 });
  s.addText("内部测算示例", { x: 8.65, y: 4.45, w: 1.5, h: 0.22, fontSize: 11, bold: true, color: C.blue, margin: 0 });
  s.addText("仅按 1270 万应届毕业生中 5% 付费、年客单价 ¥128 计算，年收入空间约 ¥8128 万；若扩展至 0-5 年跳槽和公共赛道，空间显著扩大。", { x: 8.65, y: 4.85, w: 3.55, h: 0.86, fontSize: 11.2, color: C.ink, margin: 0, fit: "shrink" });
  addSource(s, "来源：教育部/新华社，国家统计局分年龄组失业率，艾瑞咨询《中国网络招聘行业报告》，国信证券引用沙利文数据。");
}

// 6 Product positioning
{
  const s = slide("产品定位：把 AI 从“回答问题”推进到“完成下一步”", "POSITIONING");
  s.addText("JobPal 的产品机会不在于比招聘平台职位更多，而在于比招聘平台更懂求职者自己的全过程。", { x: 0.8, y: 1.26, w: 10.9, h: 0.34, fontSize: 14.3, color: C.muted, margin: 0 });
  const rows = [
    ["招聘平台", "职位供给、公司曝光、在线沟通", "求职者仍需自己判断、记录、跟进、复盘"],
    ["简历工具", "生成或润色简历文本", "通常不管理投递、面试和后续决策"],
    ["通用 AI", "可问答、可润色、可模拟面试", "上下文散、动作不可沉淀、无法形成求职数据资产"],
    ["JobPal", "职位 + 简历 + 投递 + 面试 + AI Agent + 数据看板", "把建议转成可点击卡片动作，并回写到求职系统"]
  ];
  const y0 = 2.0;
  ["类型", "擅长", "缺口 / JobPal 机会"].forEach((h, i) => {
    s.addText(h, { x: [0.82, 2.65, 7.0][i], y: y0 - 0.34, w: [1.4, 3.7, 4.7][i], h: 0.2, fontSize: 9.5, bold: true, color: C.red, margin: 0 });
  });
  rows.forEach((r, i) => {
    const y = y0 + i * 0.88;
    s.addText(r[0], { x: 0.82, y, w: 1.35, h: 0.26, fontSize: 11.3, bold: true, color: i === 3 ? C.red : C.ink, margin: 0 });
    s.addText(r[1], { x: 2.65, y, w: 3.9, h: 0.34, fontSize: 10.7, color: C.ink, margin: 0, fit: "shrink" });
    s.addText(r[2], { x: 7.0, y, w: 5.15, h: 0.36, fontSize: 10.7, color: i === 3 ? C.ink : C.muted, bold: i === 3, margin: 0, fit: "shrink" });
    sectionLine(s, 0.82, y + 0.56, 11.35, i === 3 ? C.red : C.rule);
  });
  s.addText("定位表达", { x: 0.82, y: 6.04, w: 1.2, h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  s.addText("JobPal = 求职 CRM + AI 简历顾问 + 岗位匹配引擎 + 面试/Offer 工作台。", { x: 2.0, y: 5.98, w: 7.9, h: 0.28, fontSize: 13.5, bold: true, color: C.ink, margin: 0, fit: "shrink" });
}

// 7 Current features
{
  const s = slide("现有功能基础：JobPal 已经覆盖求职闭环的关键节点", "CURRENT PRODUCT");
  const features = [
    ["职位探索", "职位搜索、筛选、收藏、详情页、后端智能排序。"],
    ["首页管理", "职位状态、申请进度、职位详情、备注、归档。"],
    ["AI 助手", "流式对话、多 persona、阶段建议、快捷入口。"],
    ["动作卡片", "职位结果卡、简历卡、确认卡、面试准备卡、表单卡。"],
    ["简历工作台", "简历管理、模板、结构化生成、优化、PDF 导出。"],
    ["JD 匹配", "简历与 JD 匹配评分、亮点、差距、修改建议。"],
    ["面试管理", "面试信息解析、面试日历、准备事项、反馈。"],
    ["数据分析", "投递漏斗、趋势、响应率、录用率、下一步建议。"],
    ["公共赛道", "考公版：岗位、考试、报名、笔试、面试节点。"],
    ["商业化", "月/季/年/终身会员、免费限制、兑换码渠道。"],
  ];
  features.forEach((f, i) => {
    const col = i % 2;
    const row = Math.floor(i / 2);
    const x = 0.82 + col * 6.08;
    const y = 1.38 + row * 0.98;
    s.addText(f[0], { x, y, w: 1.35, h: 0.22, fontSize: 11.4, bold: true, color: [C.red, C.blue, C.green, C.gold, C.navy][i % 5], margin: 0, fit: "shrink" });
    s.addText(f[1], { x: x + 1.58, y, w: 4.2, h: 0.28, fontSize: 10.4, color: C.ink, margin: 0, fit: "shrink" });
    sectionLine(s, x, y + 0.47, 5.5, C.rule);
  });
  addSource(s, "基于当前代码与 PRD：JobExploreView、AIChatView、AIAgentCard、AIJobSearchStage、PublicTrackModels、StoreKit、backend AI/JD/job/redeem routes。");
}

// 8 Workflow
{
  const s = slide("核心闭环：一次求职行为能在系统里持续推进", "USER FLOW");
  const flow = [
    ["1", "设置意向", "岗位、城市、薪资、经验"],
    ["2", "发现机会", "搜索、推荐、公共赛道"],
    ["3", "判断匹配", "JD 解析 + 简历匹配"],
    ["4", "优化材料", "简历结构化生成/优化"],
    ["5", "加入管理", "投递状态、面试、备注"],
    ["6", "AI 推进", "阶段建议、卡片动作、跟进"],
  ];
  flow.forEach((f, i) => {
    const x = 0.84 + i * 2.02;
    s.addShape(pptx.ShapeType.roundRect, { x, y: 2.2, w: 1.42, h: 1.18, rectRadius: 0.08, fill: { color: i % 2 ? "F4F8FF" : "FFF7EC" }, line: { color: i % 2 ? "B9CCF6" : "E6C98F", width: 0.8 } });
    s.addText(f[0], { x: x + 0.14, y: 2.33, w: 0.25, h: 0.22, fontFace: "Avenir Next", fontSize: 12, bold: true, color: i % 2 ? C.blue : C.red, margin: 0 });
    s.addText(f[1], { x: x + 0.14, y: 2.72, w: 1.1, h: 0.22, fontSize: 11.2, bold: true, color: C.ink, margin: 0, fit: "shrink" });
    s.addText(f[2], { x: x + 0.14, y: 3.05, w: 1.1, h: 0.26, fontSize: 7.6, color: C.muted, margin: 0, fit: "shrink" });
    if (i < flow.length - 1) {
      s.addShape(pptx.ShapeType.line, { x: x + 1.5, y: 2.79, w: 0.39, h: 0, line: { color: C.rule, width: 1.2 } });
    }
  });
  s.addShape(pptx.ShapeType.arc, { x: 1.42, y: 4.05, w: 9.7, h: 1.08, line: { color: C.red, width: 1.8 } });
  s.addText("关键壁垒：所有动作会沉淀成职位、简历、面试、画像和阶段数据；下一次 AI 建议会更贴近用户。", { x: 1.62, y: 5.35, w: 10.3, h: 0.42, fontSize: 17, bold: true, color: C.ink, align: "center", margin: 0, fit: "shrink" });
  s.addText("这使 JobPal 不是一次性工具，而是越用越懂用户的求职系统。", { x: 2.3, y: 5.9, w: 8.4, h: 0.28, fontSize: 12.3, color: C.muted, align: "center", margin: 0 });
}

// 9 AI Agent
{
  const s = slide("AI Agent 差异化：卡片化动作让建议可执行、可回写", "AI AGENT");
  twoCol(s,
    "传统 AI 求职助手的问题",
    [
      "回答长、建议散，用户还要自己复制、整理、执行。",
      "一次对话结束后，简历、职位、投递状态没有沉淀。",
      "缺少风险确认和状态回写，无法承担严肃求职流程。",
      "用户越聊越多，但系统并没有真正推进求职进度。"
    ],
    "JobPal 现有机制",
    [
      "统一卡片协议：job_result、resume_result、progress、interview_prep、confirm、form。",
      "动作类型覆盖：搜职位、保存职位、加入首页、优化简历、解析职业档案、Offer 比较。",
      "状态可回写：按钮执行后显示成功/失败，确认卡折叠，结果卡保留后续动作。",
      "阶段建议：根据探索、简历打磨、投递、面试、等待、决策阶段给下一步。"
    ]
  );
  addSource(s, "来源：阶段三 AI 对话优化 PRD 与 AIAgentCard / AIJobSearchStage 实现。");
}

// 10 Public track
{
  const s = slide("公共赛道是重要差异化：不是所有求职都长得像互联网投递", "PUBLIC TRACK");
  s.addText("考公、事业单位、银行、央国企、国聘等场景有更强的流程、时间线和规则管理需求。JobPal 已经有 publicTrack 模式。", { x: 0.76, y: 1.22, w: 11.2, h: 0.42, fontSize: 14, color: C.muted, margin: 0, fit: "shrink" });
  const cats = ["公务员", "事业单位", "银行", "央国企", "国聘"];
  cats.forEach((c, i) => pill(s, c, 0.86 + i * 1.25, 2.0, 0.95, [C.red, C.gold, C.blue, C.green, C.red][i], ["F4D9D5", "F7E8C5", "DCE8FF", "DDF0E9", "F4D9D5"][i]));
  const timeline = [
    "报名开始", "报名截止", "资格审核", "缴费截止", "准考证", "笔试", "面试", "体检/政审"
  ];
  timeline.forEach((t, i) => {
    const x = 0.9 + i * 1.48;
    s.addShape(pptx.ShapeType.ellipse, { x, y: 3.24, w: 0.28, h: 0.28, fill: { color: i === 1 ? C.red : C.blue }, line: { color: i === 1 ? C.red : C.blue } });
    if (i < timeline.length - 1) s.addShape(pptx.ShapeType.line, { x: x + 0.29, y: 3.38, w: 1.18, h: 0, line: { color: C.rule, width: 1 } });
    s.addText(t, { x: x - 0.27, y: 3.72, w: 0.88, h: 0.28, fontSize: 8.5, color: C.ink, align: "center", margin: 0, fit: "shrink" });
  });
  bulletList(s, [
    "公共赛道岗位信息不只看“职位匹配”，还看地区、学历、专业、户籍、政治面貌、应届身份、报名节点。",
    "节点错过成本远高于普通投递，提醒和时间线管理是天然高频价值。",
    "适合做毕业季和备考季增长，形成区别于招聘平台和简历工具的产品记忆。"
  ], 0.86, 5.02, 11.4, 1.1, { size: 12 });
}

// 11 Business model
{
  const s = slide("商业模式：免费增值起步，订阅转化为核心收入", "BUSINESS MODEL");
  const plans = [
    ["免费版", "职位记录最多 3 个\n每个职位面试记录最多 2 个\n简历 1 份\nAI 使用约 15 次/月", "获客与体验核心闭环"],
    ["Pro 月度", "¥28/月\n无限职位、面试、简历管理\nAI 智能解析/助手\n数据同步", "毕业季、短周期求职"],
    ["Pro 季度", "¥48/季度\n覆盖 2-3 个月集中求职周期\n比月度更优惠", "主推转化档位"],
    ["Pro 年度/终身", "¥128/年 / ¥398 终身\n长期职业档案和跳槽周期管理", "高价值用户和长期留存"],
  ];
  plans.forEach((p, i) => {
    const x = 0.78 + i * 3.05;
    s.addText(p[0], { x, y: 1.58, w: 2.25, h: 0.25, fontSize: 13, bold: true, color: [C.muted, C.red, C.blue, C.green][i], margin: 0, fit: "shrink" });
    s.addText(p[1], { x, y: 2.05, w: 2.45, h: 1.45, fontSize: 10.3, color: C.ink, margin: 0.02, fit: "shrink", breakLine: false });
    sectionLine(s, x, 3.76, 2.38, [C.rule, C.red, C.blue, C.green][i]);
    s.addText(p[2], { x, y: 4.06, w: 2.45, h: 0.55, fontSize: 10.2, bold: true, color: C.muted, margin: 0, fit: "shrink" });
  });
  s.addText("渠道商业化补充", { x: 0.82, y: 5.55, w: 1.7, h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  s.addText("兑换码体系适合做校园合作、KOL 试用、社群团购、机构批量赠送和客服补偿，并能精确追踪渠道来源与核销结果。", { x: 2.58, y: 5.48, w: 9.2, h: 0.36, fontSize: 12, color: C.ink, margin: 0, fit: "shrink" });
  addSource(s, "价格和权益来自 JobPal StoreKit 配置与本地化文案：¥28/月、¥48/季度、¥128/年、¥398 终身。");
}

// 12 GTM
{
  const s = slide("增长策略：围绕求职节点，而不是泛流量", "GO TO MARKET");
  const phases = [
    ["毕业季", "3-6 月：校招、春招、论文答辩后集中求职", "校园社群、就业办、学生 KOL、简历修改活动"],
    ["秋招季", "8-11 月：实习转正、秋招、国企校招", "岗位清单、批量投递计划、面试准备模板"],
    ["公考/央国企节点", "公告发布、报名截止、笔试面试前", "节点提醒、公共赛道内容、备考社群合作"],
    ["跳槽窗口", "春节后、年中绩效后、年底调薪前", "薪资/Offer 比较、JD 匹配、简历刷新"]
  ];
  phases.forEach((p, i) => {
    const y = 1.48 + i * 1.18;
    s.addText(p[0], { x: 0.85, y, w: 1.35, h: 0.22, fontSize: 12, bold: true, color: [C.red, C.blue, C.gold, C.green][i], margin: 0, fit: "shrink" });
    s.addText(p[1], { x: 2.45, y, w: 3.85, h: 0.28, fontSize: 10.8, color: C.ink, margin: 0, fit: "shrink" });
    s.addText(p[2], { x: 6.7, y, w: 5.3, h: 0.28, fontSize: 10.8, color: C.muted, margin: 0, fit: "shrink" });
    sectionLine(s, 0.85, y + 0.55, 11.2, C.rule);
  });
  s.addText("建议增长打法", { x: 0.85, y: 6.04, w: 1.6, h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  s.addText("用“简历/JD 匹配报告 + 求职进度看板”做分享入口，用兑换码做渠道归因，用公共赛道节点做内容钩子。", { x: 2.35, y: 5.98, w: 9.2, h: 0.28, fontSize: 12.2, color: C.ink, margin: 0, fit: "shrink" });
}

// 13 Roadmap
{
  const s = slide("发展战略：先闭环，再数据化，最后平台化", "ROADMAP");
  const phases = [
    ["0-6 个月", "打磨核心闭环", ["AI 页主路径优化", "职位 -> JD 匹配 -> 简历优化 -> 投递管理打通", "公共赛道时间线体验强化", "完善 Pro 转化和兑换码渠道"]],
    ["6-12 个月", "做深个人画像", ["职业档案结构化", "多简历/多岗位策略", "面试准备与复盘模板", "数据看板驱动下一步建议"]],
    ["12-24 个月", "扩展增长与供给", ["更多职位来源和公司官网抓取", "校园/社群/机构合作", "公共赛道数据库增强", "Offer 比较与薪资决策"]],
    ["24 个月+", "职业操作系统", ["长期职业档案", "技能补齐路径", "跳槽周期管理", "B2B2C 高校/机构服务"]]
  ];
  phases.forEach((p, i) => {
    const x = 0.74 + i * 3.08;
    s.addText(p[0], { x, y: 1.45, w: 1.45, h: 0.22, fontFace: "Avenir Next", fontSize: 10.5, bold: true, color: [C.red, C.blue, C.green, C.gold][i], margin: 0 });
    s.addText(p[1], { x, y: 1.86, w: 2.4, h: 0.32, fontSize: 14.2, bold: true, color: C.ink, margin: 0, fit: "shrink" });
    bulletList(s, p[2], x, 2.42, 2.35, 2.55, { size: 9.4, space: 2 });
    sectionLine(s, x, 5.35, 2.35, [C.red, C.blue, C.green, C.gold][i]);
  });
  s.addText("战略原则：每一步都围绕“让用户下一步更明确、更容易执行、更能沉淀数据”。", { x: 1.45, y: 6.08, w: 10.2, h: 0.32, fontSize: 14.8, bold: true, color: C.ink, align: "center", margin: 0, fit: "shrink" });
}

// 14 Metrics
{
  const s = slide("关键指标：不要只看下载量，要看求职闭环是否被使用", "METRICS");
  const metrics = [
    ["激活", "完成求职意向 + 添加/收藏第一个岗位", "首日激活率、首个岗位添加率"],
    ["价值", "完成一次 JD 匹配或简历优化", "AI 功能使用率、报告完成率"],
    ["闭环", "职位进入首页管理并更新状态", "收藏到管理转化率、状态更新频次"],
    ["留存", "每周回来查看/更新求职进度", "W1/W4 留存、每周活跃求职机会数"],
    ["商业化", "触达 Pro 权益限制后转化", "付费转化率、ARPPU、退款率"],
  ];
  metrics.forEach((m, i) => {
    const y = 1.4 + i * 0.95;
    s.addText(m[0], { x: 0.85, y, w: 0.9, h: 0.22, fontSize: 12, bold: true, color: [C.red, C.blue, C.green, C.gold, C.navy][i], margin: 0 });
    s.addText(m[1], { x: 2.15, y, w: 4.9, h: 0.28, fontSize: 11.2, color: C.ink, margin: 0, fit: "shrink" });
    s.addText(m[2], { x: 7.55, y, w: 4.3, h: 0.28, fontSize: 11.2, color: C.muted, margin: 0, fit: "shrink" });
    sectionLine(s, 0.85, y + 0.52, 11.0, C.rule);
  });
  s.addText("北极星指标建议", { x: 0.85, y: 6.12, w: 1.65, h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  s.addText("每周被 JobPal 推进的有效求职机会数：新增/收藏、匹配、投递、面试、跟进、归档都算一次可追踪推进。", { x: 2.43, y: 6.06, w: 9.45, h: 0.28, fontSize: 12, color: C.ink, margin: 0, fit: "shrink" });
}

// 15 Competitive advantage
{
  const s = slide("竞争壁垒：工作流数据 + AI 动作协议 + 垂直场景", "MOAT");
  const pillars = [
    ["数据壁垒", "用户持续沉淀职位、简历、面试、偏好、阶段和决策数据。"],
    ["执行壁垒", "AI 卡片动作能保存职位、更新状态、解析简历、推进下一步。"],
    ["场景壁垒", "覆盖普通求职和公共赛道，流程复杂度比单点工具更高。"],
    ["商业化壁垒", "订阅、终身会员、兑换码和渠道归因已具备基础。"],
  ];
  pillars.forEach((p, i) => {
    const x = 0.88 + (i % 2) * 6.0;
    const y = 1.65 + Math.floor(i / 2) * 2.0;
    s.addText(p[0], { x, y, w: 1.7, h: 0.26, fontSize: 15, bold: true, color: [C.red, C.blue, C.green, C.gold][i], margin: 0 });
    s.addText(p[1], { x, y: y + 0.52, w: 4.85, h: 0.58, fontSize: 12.2, color: C.ink, margin: 0, fit: "shrink" });
    sectionLine(s, x, y + 1.32, 4.7, [C.red, C.blue, C.green, C.gold][i]);
  });
  s.addText("最重要的防守点不是模型本身，而是用户把求职过程交给 JobPal 后形成的连续上下文。", { x: 1.25, y: 5.98, w: 10.6, h: 0.35, fontSize: 17, bold: true, color: C.ink, align: "center", margin: 0, fit: "shrink" });
}

// 16 Financial assumptions
{
  const s = slide("财务假设：用保守订阅模型验证商业可行性", "FINANCIAL MODEL");
  const headerY = 1.42;
  ["情景", "注册用户", "付费率", "年 ARPPU", "年收入"].forEach((h, i) => {
    s.addText(h, { x: [0.95, 3.15, 5.1, 7.05, 9.1][i], y: headerY, w: [1.4, 1.3, 1.2, 1.2, 1.45][i], h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  });
  const rows = [
    ["种子验证", "5 万", "3%", "¥96", "¥14.4 万"],
    ["毕业季突破", "50 万", "4%", "¥108", "¥216 万"],
    ["细分市场领先", "200 万", "5%", "¥128", "¥1280 万"],
    ["多渠道扩展", "800 万", "6%", "¥148", "¥7104 万"],
  ];
  rows.forEach((r, i) => {
    const y = 1.9 + i * 0.78;
    r.forEach((cell, j) => {
      s.addText(cell, { x: [0.95, 3.15, 5.1, 7.05, 9.1][j], y, w: [1.75, 1.35, 1.2, 1.2, 1.75][j], h: 0.23, fontSize: 12, bold: j === 4, color: j === 4 ? C.red : C.ink, margin: 0, fit: "shrink" });
    });
    sectionLine(s, 0.95, y + 0.45, 9.95, C.rule);
  });
  s.addText("说明", { x: 0.95, y: 5.48, w: 0.7, h: 0.18, fontSize: 10, bold: true, color: C.red, margin: 0 });
  s.addText("该模型只计算 C 端订阅，不含终身会员一次性收入、校园/机构批量采购、职业咨询合作、企业招聘增值服务。实际收入上限取决于用户留存、AI 成本、渠道 CAC 和 Pro 权益设计。", { x: 1.72, y: 5.4, w: 9.7, h: 0.48, fontSize: 11.2, color: C.ink, margin: 0, fit: "shrink" });
}

// 17 Risks
{
  const s = slide("风险与应对：重点管理供给质量、AI 成本和主路径清晰度", "RISKS");
  const risks = [
    ["职位供给质量", "爬虫来源少、岗位过期或重复会伤害信任。", "优先做去重、过期检测、详情抓取、来源标记和用户反馈闭环。"],
    ["AI 成本", "高频解析和对话会推高模型成本。", "免费额度、会员限额、缓存、结构化模板、轻重模型分层。"],
    ["产品复杂度", "AI 页承担首页、聊天、工作台和业务入口，容易主路径不清。", "按 PRD 拆分冷启动态和会话态，收敛常驻快捷入口。"],
    ["平台依赖", "App Store 订阅、爬虫合规、模型 API 都有外部约束。", "会员真相后端化、合规来源、模型供应商可替换。"],
    ["同质化竞争", "通用 AI 和招聘平台都可能加入简历/匹配功能。", "用工作流数据、公共赛道和动作卡片构建差异。"],
  ];
  risks.forEach((r, i) => {
    const y = 1.32 + i * 0.98;
    s.addText(r[0], { x: 0.8, y, w: 1.7, h: 0.22, fontSize: 11.5, bold: true, color: [C.red, C.blue, C.green, C.gold, C.navy][i], margin: 0, fit: "shrink" });
    s.addText(r[1], { x: 2.75, y, w: 3.7, h: 0.28, fontSize: 10.7, color: C.ink, margin: 0, fit: "shrink" });
    s.addText(r[2], { x: 6.92, y, w: 5.05, h: 0.32, fontSize: 10.7, color: C.muted, margin: 0, fit: "shrink" });
    sectionLine(s, 0.8, y + 0.52, 11.2, C.rule);
  });
}

// 18 Ask
{
  const s = slide("下一步：把 JobPal 做成“每天都能推进一点”的求职产品", "NEXT STEPS");
  s.addText("建议立即聚焦 5 个可落地动作", { x: 0.82, y: 1.3, w: 4.4, h: 0.3, fontSize: 16, bold: true, color: C.ink, margin: 0 });
  const next = [
    ["1", "完善 BP 和融资/合作版本", "准备 10 页投资人版、20 页详细版、校园合作版。"],
    ["2", "打磨主闭环 Demo", "确保职位探索、JD 匹配、简历优化、加入首页和 AI 卡片连贯。"],
    ["3", "做毕业季增长实验", "用兑换码追踪 5-10 个校园/KOL/社群渠道。"],
    ["4", "强化公共赛道", "做一组考公/央国企节点模板，形成差异化传播。"],
    ["5", "搭建指标看板", "跟踪激活、AI 使用、职位推进、留存和付费转化。"],
  ];
  next.forEach((n, i) => {
    const y = 2.0 + i * 0.72;
    s.addText(n[0], { x: 0.88, y, w: 0.28, h: 0.22, fontFace: "Avenir Next", fontSize: 12, bold: true, color: C.red, margin: 0 });
    s.addText(n[1], { x: 1.35, y, w: 2.8, h: 0.22, fontSize: 11.7, bold: true, color: C.ink, margin: 0, fit: "shrink" });
    s.addText(n[2], { x: 4.35, y, w: 6.6, h: 0.24, fontSize: 10.7, color: C.muted, margin: 0, fit: "shrink" });
  });
  s.addText("最终愿景", { x: 0.9, y: 6.08, w: 1.1, h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  s.addText("让每个年轻求职者都有一个懂自己、能执行、会复盘、能长期陪伴的职业操作系统。", { x: 2.0, y: 5.98, w: 9.5, h: 0.32, fontSize: 15, bold: true, color: C.ink, margin: 0, fit: "shrink" });
}

// 19 Appendix sources
{
  const s = slide("附录：数据来源与现有功能依据", "APPENDIX");
  const sources = [
    "2026 届高校毕业生预计 1270 万：教育部 / 新华社公开报道。",
    "青年失业率：国家统计局分年龄组调查失业率，不含在校生口径。",
    "中国网络招聘市场规模 183 亿元：艾瑞咨询《中国网络招聘行业报告》。",
    "中国招聘服务市场 2028 年 0.59 万亿元预测：国信证券引用沙利文数据。",
    "现有产品功能依据：JobPal-Ios README、MainTabView、AIChatViewModel、AIAgentCard、AIJobSearchStage、PublicTrackModels、StoreKit 配置。",
    "后端功能依据：FastAPI backend README，resume/jd/interview/job/chat/payment/redeem_code/saved_jobs/sync/usage routes，job_ranking_service 和 scraper worker。"
  ];
  bulletList(s, sources, 0.84, 1.38, 11.35, 3.35, { size: 11.5, space: 4 });
  s.addText("可补充材料", { x: 0.84, y: 5.28, w: 1.2, h: 0.2, fontSize: 10.5, bold: true, color: C.red, margin: 0 });
  s.addText("正式对外版本建议补入：真实用户访谈、当前 DAU/MAU、留存、AI 调用成本、职位库规模、Pro 转化漏斗、渠道 CAC、竞品截图和 App Store 数据。", { x: 2.05, y: 5.22, w: 9.7, h: 0.45, fontSize: 11.4, color: C.ink, margin: 0, fit: "shrink" });
}

const outDir = path.join(__dirname, "output");
fs.mkdirSync(outDir, { recursive: true });
const outPath = path.join(outDir, "JobPal_商业计划书_BP.pptx");
pptx.writeFile({ fileName: outPath });
