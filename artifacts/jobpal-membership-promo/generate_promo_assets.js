const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const outDir = __dirname;
const root = path.resolve(outDir, "../..");
const logoPath = path.join(root, "JobPal-backend/app/web/assets/jobpal-logo.png");
const chromePath = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const logoData = fs.readFileSync(logoPath).toString("base64");
const logoHref = `data:image/png;base64,${logoData}`;

const font = `"PingFang SC, Hiragino Sans GB, Microsoft YaHei, Arial, sans-serif"`;

function esc(text) {
  return String(text)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;");
}

function textBlock(lines, x, y, size, color, weight = 700, gap = Math.round(size * 1.38), extra = "") {
  return lines
    .map((line, index) => {
      const yy = y + index * gap;
      return `<text x="${x}" y="${yy}" font-family=${font} font-size="${size}" font-weight="${weight}" fill="${color}" ${extra}>${esc(line)}</text>`;
    })
    .join("\n");
}

function logoMark(x, y, size, labelColor = "#101828", subColor = "#667085") {
  return `
  <g transform="translate(${x} ${y})">
    <rect x="0" y="0" width="${size}" height="${size}" rx="${Math.round(size * 0.24)}" fill="#ffffff" filter="url(#tinyShadow)"/>
    <image href="${logoHref}" x="${Math.round(size * 0.08)}" y="${Math.round(size * 0.08)}" width="${Math.round(size * 0.84)}" height="${Math.round(size * 0.84)}"/>
    <text x="${size + 22}" y="${Math.round(size * 0.45)}" font-family=${font} font-size="${Math.round(size * 0.27)}" font-weight="950" fill="${labelColor}">JobPal 求职记</text>
    <text x="${size + 22}" y="${Math.round(size * 0.76)}" font-family=${font} font-size="${Math.round(size * 0.16)}" font-weight="700" fill="${subColor}">AI 求职管理助手</text>
  </g>`;
}

function defs() {
  return `
  <defs>
    <linearGradient id="appBlue" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#35d8ff"/>
      <stop offset="100%" stop-color="#1677ff"/>
    </linearGradient>
    <linearGradient id="mint" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#e7fff5"/>
      <stop offset="100%" stop-color="#eaf3ff"/>
    </linearGradient>
    <linearGradient id="warm" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#fff7ed"/>
      <stop offset="100%" stop-color="#fff1f2"/>
    </linearGradient>
    <linearGradient id="darkBlue" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#101828"/>
      <stop offset="100%" stop-color="#184e9f"/>
    </linearGradient>
    <linearGradient id="priceHot" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#ff4d4f"/>
      <stop offset="100%" stop-color="#ff9f1c"/>
    </linearGradient>
    <filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="18" stdDeviation="18" flood-color="#0f172a" flood-opacity="0.14"/>
    </filter>
    <filter id="tinyShadow" x="-25%" y="-25%" width="150%" height="150%">
      <feDropShadow dx="0" dy="8" stdDeviation="8" flood-color="#0f172a" flood-opacity="0.10"/>
    </filter>
    <style>
      text { letter-spacing: 0; }
    </style>
  </defs>`;
}

function bg(width, height, mode = "light") {
  if (mode === "dark") {
    return `
    <rect width="${width}" height="${height}" fill="url(#darkBlue)"/>
    <circle cx="${Math.round(width * 0.88)}" cy="${Math.round(height * 0.14)}" r="${Math.round(width * 0.24)}" fill="#41d6ff" opacity="0.18"/>
    <circle cx="${Math.round(width * 0.08)}" cy="${Math.round(height * 0.82)}" r="${Math.round(width * 0.30)}" fill="#ffb84d" opacity="0.16"/>
    <path d="M0 ${Math.round(height * 0.24)} C ${Math.round(width * 0.24)} ${Math.round(height * 0.13)}, ${Math.round(width * 0.38)} ${Math.round(height * 0.31)}, ${Math.round(width * 0.62)} ${Math.round(height * 0.18)} S ${Math.round(width * 0.9)} ${Math.round(height * 0.2)}, ${width} ${Math.round(height * 0.11)} V0 H0 Z" fill="#ffffff" opacity="0.08"/>`;
  }
  return `
  <rect width="${width}" height="${height}" fill="#f7fbff"/>
  <rect width="${width}" height="${height}" fill="url(#mint)" opacity="0.92"/>
  <circle cx="${Math.round(width * 0.86)}" cy="${Math.round(height * 0.12)}" r="${Math.round(width * 0.22)}" fill="#b7ebff" opacity="0.70"/>
  <circle cx="${Math.round(width * 0.12)}" cy="${Math.round(height * 0.9)}" r="${Math.round(width * 0.27)}" fill="#ffe4bd" opacity="0.66"/>
  <path d="M0 0 H${width} V${Math.round(height * 0.2)} C ${Math.round(width * 0.76)} ${Math.round(height * 0.12)}, ${Math.round(width * 0.58)} ${Math.round(height * 0.24)}, ${Math.round(width * 0.35)} ${Math.round(height * 0.13)} C ${Math.round(width * 0.17)} ${Math.round(height * 0.05)}, ${Math.round(width * 0.07)} ${Math.round(height * 0.08)}, 0 ${Math.round(height * 0.14)} Z" fill="#ffffff" opacity="0.72"/>`;
}

function check(x, y, color = "#1677ff") {
  return `<path d="M${x} ${y + 10} l10 10 l22 -26" fill="none" stroke="${color}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>`;
}

function pricePill(x, y, label, price, width = 204, hot = false) {
  return `
  <g transform="translate(${x} ${y})">
    <rect x="0" y="0" width="${width}" height="92" rx="28" fill="${hot ? "url(#priceHot)" : "#ffffff"}" filter="url(#tinyShadow)"/>
    <text x="24" y="35" font-family=${font} font-size="24" font-weight="900" fill="${hot ? "#ffffff" : "#184e9f"}">${esc(label)}</text>
    <text x="24" y="73" font-family=${font} font-size="36" font-weight="950" fill="${hot ? "#ffffff" : "#101828"}">￥${esc(price)}</text>
  </g>`;
}

function featureChip(x, y, text, color = "#1677ff") {
  return `
  <g transform="translate(${x} ${y})">
    <rect x="0" y="0" width="${Math.max(166, text.length * 24 + 48)}" height="48" rx="24" fill="#ffffff" opacity="0.94"/>
    <circle cx="28" cy="24" r="9" fill="${color}"/>
    <text x="48" y="32" font-family=${font} font-size="22" font-weight="850" fill="#344054">${esc(text)}</text>
  </g>`;
}

function coverSvg() {
  const w = 1080;
  const h = 1440;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">
  ${defs()}
  ${bg(w, h, "dark")}
  ${logoMark(72, 72, 96, "#ffffff", "#cfe8ff")}

  <g transform="translate(72 235)">
    <rect x="0" y="0" width="258" height="58" rx="29" fill="#ffffff" opacity="0.16"/>
    <text x="30" y="39" font-family=${font} font-size="25" font-weight="900" fill="#ffffff">Pro 会员限时价</text>
  </g>

  ${textBlock(["JobPal Pro", "会员开通"], 72, 415, 104, "#ffffff", 950, 116)}
  <text x="72" y="680" font-family=${font} font-size="34" font-weight="800" fill="#dff5ff">求职记录、AI 简历优化、JD 匹配分析，一次解锁</text>

  <g transform="translate(72 770)" filter="url(#shadow)">
    <rect x="0" y="0" width="936" height="420" rx="42" fill="#ffffff"/>
    <text x="48" y="72" font-family=${font} font-size="36" font-weight="950" fill="#101828">开通后你能获得</text>
    <g transform="translate(48 120)">
      ${check(0, 0)}
      <text x="56" y="30" font-family=${font} font-size="30" font-weight="850" fill="#101828">无限职位 / 面试 / 简历管理</text>
    </g>
    <g transform="translate(48 194)">
      ${check(0, 0)}
      <text x="56" y="30" font-family=${font} font-size="30" font-weight="850" fill="#101828">AI 助手不限次数，帮你拆 JD、改简历</text>
    </g>
    <g transform="translate(48 268)">
      ${check(0, 0)}
      <text x="56" y="30" font-family=${font} font-size="30" font-weight="850" fill="#101828">匹配度分析 + 面试通知解析 + PDF 导出</text>
    </g>
    <g transform="translate(48 338)">
      <rect x="0" y="0" width="840" height="50" rx="25" fill="#edf6ff"/>
      <text x="34" y="34" font-family=${font} font-size="24" font-weight="850" fill="#184e9f">适合海投、春招秋招、转码转岗、每天追踪进度的人</text>
    </g>
  </g>

  <g transform="translate(72 1225)">
    ${pricePill(0, 0, "月度", "28", 204, false)}
    ${pricePill(234, 0, "季度", "48", 204, true)}
    ${pricePill(468, 0, "年度", "128", 204, false)}
    ${pricePill(702, 0, "终身", "398", 204, false)}
  </g>

  <text x="72" y="1372" font-family=${font} font-size="28" font-weight="900" fill="#ffffff">私信开通 ｜ 账号安全 ｜ 不共享密码</text>
</svg>`;
}

const rows = [
  ["职位记录", "最多 3 个", "不限数量，海投也能管得住"],
  ["面试记录", "每个职位最多 2 条", "每个职位不限面试轮次"],
  ["简历管理", "最多 1 份简历", "多份简历，按岗位方向管理"],
  ["AI 助手", "月度调用限额", "无调用次数限制"],
  ["AI 智能解析", "基础能力受限", ["JD 解析 / 简历优化 / 匹配分析", "面试通知解析"]],
  ["数据导出", "不支持", "求职数据可导出 PDF"],
  ["对话历史", "记录能力受限", "保存所有 AI 对话记录"],
  ["服务支持", "普通支持", "优先客服响应"],
];

function compareSvg() {
  const w = 1080;
  const h = 1440;
  const tableY = 330;
  const rowH = 94;
  const tableX = 58;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">
  ${defs()}
  ${bg(w, h)}
  ${logoMark(58, 56, 86)}
  <text x="58" y="220" font-family=${font} font-size="72" font-weight="950" fill="#101828">免费版 vs Pro 版</text>
  <text x="58" y="278" font-family=${font} font-size="30" font-weight="800" fill="#475467">求职越忙，越需要把记录、简历和 AI 都放开</text>

  <g transform="translate(${tableX} ${tableY})" filter="url(#shadow)">
    <rect x="0" y="0" width="964" height="${rowH * rows.length + 104}" rx="34" fill="#ffffff"/>
    <rect x="0" y="0" width="964" height="88" rx="34" fill="#eaf5ff"/>
    <text x="44" y="57" font-family=${font} font-size="28" font-weight="950" fill="#184e9f">功能</text>
    <text x="260" y="57" font-family=${font} font-size="28" font-weight="950" fill="#667085">免费版</text>
    <text x="520" y="57" font-family=${font} font-size="28" font-weight="950" fill="#1677ff">Pro 版</text>
    ${rows
      .map((row, i) => {
        const y = 88 + i * rowH;
        const line = i === rows.length - 1 ? "" : `<line x1="34" y1="${y + rowH}" x2="930" y2="${y + rowH}" stroke="#edf2f7" stroke-width="2"/>`;
        const proText = Array.isArray(row[2])
          ? `<text x="520" y="43" font-family=${font} font-size="22" font-weight="900" fill="#101828">${esc(row[2][0])}</text>
          <text x="520" y="72" font-family=${font} font-size="22" font-weight="900" fill="#101828">${esc(row[2][1])}</text>`
          : `<text x="520" y="55" font-family=${font} font-size="23" font-weight="900" fill="#101828">${esc(row[2])}</text>`;
        return `
        <g transform="translate(0 ${y})">
          <rect x="22" y="15" width="172" height="62" rx="22" fill="${i % 2 === 0 ? "#f7fbff" : "#fff8ed"}"/>
          <text x="44" y="55" font-family=${font} font-size="24" font-weight="900" fill="#101828">${esc(row[0])}</text>
          <text x="260" y="55" font-family=${font} font-size="23" font-weight="760" fill="#667085">${esc(row[1])}</text>
          ${proText}
          ${line}
        </g>`;
      })
      .join("\n")}
  </g>

  <g transform="translate(58 1270)">
    <rect x="0" y="0" width="964" height="86" rx="28" fill="#101828"/>
    <text x="38" y="55" font-family=${font} font-size="27" font-weight="900" fill="#ffffff">Pro 适合：正在海投、多岗位面试、需要 AI 改简历和追踪进度的同学</text>
  </g>
</svg>`;
}

function planCard(x, y, title, price, desc, tag, hot = false) {
  return `
  <g transform="translate(${x} ${y})" filter="url(#tinyShadow)">
    <rect x="0" y="0" width="448" height="244" rx="34" fill="${hot ? "url(#priceHot)" : "#ffffff"}"/>
    <text x="34" y="52" font-family=${font} font-size="31" font-weight="950" fill="${hot ? "#ffffff" : "#101828"}">${esc(title)}</text>
    <text x="34" y="128" font-family=${font} font-size="70" font-weight="950" fill="${hot ? "#ffffff" : "#1677ff"}">￥${esc(price)}</text>
    <text x="34" y="177" font-family=${font} font-size="25" font-weight="800" fill="${hot ? "#fff8ed" : "#475467"}">${esc(desc)}</text>
    <rect x="294" y="28" width="120" height="42" rx="21" fill="${hot ? "#ffffff" : "#edf6ff"}" opacity="${hot ? "0.94" : "1"}"/>
    <text x="354" y="57" text-anchor="middle" font-family=${font} font-size="21" font-weight="950" fill="${hot ? "#ff5a1f" : "#184e9f"}">${esc(tag)}</text>
  </g>`;
}

function pricingSvg() {
  const w = 1080;
  const h = 1440;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">
  ${defs()}
  ${bg(w, h)}
  ${logoMark(62, 58, 88)}
  <text x="62" y="220" font-family=${font} font-size="78" font-weight="950" fill="#101828">JobPal Pro 价格表</text>
  <text x="62" y="282" font-family=${font} font-size="30" font-weight="800" fill="#475467">月度 / 季度 / 年度 / 终身，一次性开通更省心</text>

  <g transform="translate(62 362)">
    ${planCard(0, 0, "月度会员", "28", "先试一个月，轻量求职", "灵活")}
    ${planCard(510, 0, "季度会员", "48", "约 ￥16/月，性价比高", "推荐", true)}
    ${planCard(0, 292, "年度会员", "128", "约 ￥10.7/月，适合长线准备", "省钱")}
    ${planCard(510, 292, "终身会员", "398", "长期求职/跳槽党，一次买断", "长期")}
  </g>

  <g transform="translate(62 1008)" filter="url(#shadow)">
    <rect x="0" y="0" width="956" height="292" rx="38" fill="#101828"/>
    <text x="42" y="62" font-family=${font} font-size="34" font-weight="950" fill="#ffffff">Pro 全部套餐均解锁</text>
    ${featureChip(42, 104, "无限职位记录")}
    ${featureChip(308, 104, "无限面试记录", "#ff8a1f")}
    ${featureChip(574, 104, "无限简历管理", "#12b76a")}
    ${featureChip(42, 174, "AI 助手不限次数", "#ff4d4f")}
    ${featureChip(356, 174, "JD 匹配分析")}
    ${featureChip(622, 174, "PDF 数据导出", "#12b76a")}
  </g>

  <text x="62" y="1372" font-family=${font} font-size="25" font-weight="800" fill="#667085">开通后按套餐有效期使用，具体权益以 JobPal 应用内实际展示为准</text>
</svg>`;
}

function xianyuSvg() {
  const w = 1080;
  const h = 1080;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">
  ${defs()}
  ${bg(w, h, "dark")}
  ${logoMark(58, 54, 92, "#ffffff", "#cfe8ff")}
  <text x="58" y="230" font-family=${font} font-size="70" font-weight="950" fill="#ffffff">JobPal Pro 会员</text>
  <text x="58" y="296" font-family=${font} font-size="34" font-weight="850" fill="#dff5ff">求职记录 + AI 简历优化 + JD 匹配分析</text>

  <g transform="translate(58 365)" filter="url(#shadow)">
    <rect x="0" y="0" width="964" height="326" rx="38" fill="#ffffff"/>
    <text x="40" y="58" font-family=${font} font-size="32" font-weight="950" fill="#101828">Pro 比免费版多什么？</text>
    <text x="40" y="120" font-family=${font} font-size="27" font-weight="850" fill="#344054">免费版：3 个职位 / 每职位 2 条面试 / 1 份简历 / AI 月度限额</text>
    <text x="40" y="176" font-family=${font} font-size="27" font-weight="900" fill="#1677ff">Pro 版：职位、面试、简历、AI 助手全部不限</text>
    <text x="40" y="232" font-family=${font} font-size="27" font-weight="850" fill="#344054">支持 JD 解析、简历优化、匹配分析、面试通知解析、PDF 导出</text>
    <rect x="40" y="264" width="438" height="44" rx="22" fill="#edf6ff"/>
    <text x="62" y="294" font-family=${font} font-size="22" font-weight="900" fill="#184e9f">海投 / 春招秋招 / 面试管理都适合</text>
  </g>

  <g transform="translate(58 740)">
    ${pricePill(0, 0, "月度", "28", 204, false)}
    ${pricePill(238, 0, "季度", "48", 204, true)}
    ${pricePill(476, 0, "年度", "128", 204, false)}
    ${pricePill(714, 0, "终身", "398", 204, false)}
  </g>

  <g transform="translate(58 908)">
    <rect x="0" y="0" width="964" height="88" rx="30" fill="#ffffff" opacity="0.96"/>
    <text x="36" y="56" font-family=${font} font-size="30" font-weight="950" fill="#101828">私信开通｜一次性价格｜不需要共享密码</text>
  </g>
</svg>`;
}

const assets = [
  ["xhs_01_cover.svg", coverSvg()],
  ["xhs_02_free_vs_pro.svg", compareSvg()],
  ["xhs_03_price_table.svg", pricingSvg()],
  ["xianyu_square_promo.svg", xianyuSvg()],
];

for (const [filename, svg] of assets) {
  fs.writeFileSync(path.join(outDir, filename), svg);
  const pngName = filename.replace(/\.svg$/, ".png");
  const size = filename.includes("xianyu") ? "1080,1080" : "1080,1440";
  execFileSync(chromePath, [
    "--headless=new",
    "--disable-gpu",
    "--hide-scrollbars",
    "--force-device-scale-factor=1",
    `--window-size=${size}`,
    `--screenshot=${path.join(outDir, pngName)}`,
    `file://${path.join(outDir, filename)}`,
  ]);
}

const copy = `# JobPal 会员宣传文案

## 闲鱼标题
JobPal Pro会员开通｜月28 季48 年128 终身398｜AI求职简历JD匹配

## 闲鱼正文
JobPal 求职记 Pro 会员开通，适合正在春招、秋招、海投、转岗、准备面试的同学。

价格：
月度会员 28 元
季度会员 48 元
年度会员 128 元
终身会员 398 元

Pro 版权益：
1. 无限职位记录，免费版最多 3 个职位
2. 无限面试记录，免费版每个职位最多 2 条
3. 无限简历管理，免费版最多 1 份简历
4. AI 助手不限次数，免费版有月度限额
5. 支持 JD 解析、简历优化、JD 匹配分析、面试通知解析
6. 支持求职数据 PDF 导出
7. 保存 AI 对话历史，优先客服响应

不需要共享密码，私信说明套餐和平台即可处理。具体权益以 JobPal 应用内展示为准。

## 小红书标题备选
1. 求职党必备：JobPal Pro 会员低价开通
2. 海投太乱？JobPal Pro 帮你把求职进度管起来
3. JobPal Pro 会员价格表：月28/季48/年128/终身398

## 小红书正文
最近在找工作、海投、改简历、准备面试的同学，可以看看 JobPal Pro。

它更像一个「AI 求职管理助手」：职位记录、面试进度、简历版本、JD 分析都能放在一起，不用再靠表格和备忘录硬撑。

免费版和 Pro 版主要区别：
免费版最多 3 个职位、每个职位最多 2 条面试、最多 1 份简历，AI 助手有月度调用限额，也不支持数据导出。

Pro 版可以解锁：
· 无限职位记录
· 无限面试记录
· 无限简历管理
· AI 助手不限次数
· JD 解析、简历优化、JD 匹配分析、面试通知解析
· 求职数据 PDF 导出
· AI 对话历史保存
· 优先客服支持

价格：
月度 28 元
季度 48 元
年度 128 元
终身 398 元

适合正在春招/秋招/实习/社招跳槽/转岗的人，尤其是同时投很多岗位、需要反复改简历和追踪面试的人。

需要开通可以私信套餐。不共享密码，具体权益以 JobPal 应用内展示为准。

## 小红书话题
#求职 #秋招 #春招 #实习 #简历优化 #AI求职 #面试准备 #求职软件 #JobPal #海投
`;

fs.writeFileSync(path.join(outDir, "promo-copy.md"), copy);

console.log(`Generated ${assets.length} SVG/PNG pairs and promo-copy.md in ${outDir}`);
