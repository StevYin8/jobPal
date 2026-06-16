const fs = require('fs');
const path = require('path');

const outDir = __dirname;
const W = 1080;
const H = 1440;
const font = 'PingFang SC, Arial Unicode MS, Heiti SC, sans-serif';

function esc(s) {
  return String(s)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function t({ x, y, text, size = 40, weight = 500, fill = '#17212f', anchor = 'start', opacity = 1, lh = 1.18, max = 999, cls = '' }) {
  const lines = Array.isArray(text) ? text : [text];
  return `<text x="${x}" y="${y}" font-family="${font}" font-size="${size}" font-weight="${weight}" fill="${fill}" text-anchor="${anchor}" opacity="${opacity}" class="${cls}">${lines
    .map((line, i) => `<tspan x="${x}" dy="${i === 0 ? 0 : size * lh}">${esc(line).slice(0, max)}</tspan>`)
    .join('')}</text>`;
}

function rect({ x, y, w, h, r = 28, fill = '#fff', stroke = 'none', sw = 0, opacity = 1 }) {
  return `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill}" stroke="${stroke}" stroke-width="${sw}" opacity="${opacity}"/>`;
}

function pill(x, y, label, fill, color = '#fff', w = 0) {
  const width = w || Math.max(130, label.length * 30 + 48);
  return `${rect({ x, y, w: width, h: 58, r: 29, fill })}${t({ x: x + width / 2, y: y + 39, text: label, size: 25, weight: 700, fill: color, anchor: 'middle' })}`;
}

function bg(titleMeta = '') {
  return `
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#fff7ea"/>
      <stop offset="48%" stop-color="#f8fbff"/>
      <stop offset="100%" stop-color="#eef8f5"/>
    </linearGradient>
    <linearGradient id="hot" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#ff4d3d"/>
      <stop offset="100%" stop-color="#ff8a2a"/>
    </linearGradient>
    <linearGradient id="cool" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#1264ff"/>
      <stop offset="100%" stop-color="#11a894"/>
    </linearGradient>
    <filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="18" stdDeviation="16" flood-color="#14213d" flood-opacity="0.10"/>
    </filter>
  </defs>
  <rect width="${W}" height="${H}" fill="url(#bg)"/>
  <circle cx="940" cy="140" r="170" fill="#ffddd1" opacity="0.58"/>
  <circle cx="128" cy="1258" r="230" fill="#d8f2ea" opacity="0.74"/>
  <circle cx="958" cy="1230" r="150" fill="#d8e8ff" opacity="0.68"/>
  <path d="M0 225 C170 155 320 258 500 194 C700 124 856 133 1080 46 L1080 0 L0 0 Z" fill="#ffffff" opacity="0.52"/>
  <text x="56" y="72" font-family="${font}" font-size="24" fill="#667085" font-weight="600">${esc(titleMeta)}</text>`;
}

function footer(page) {
  return `
  <line x1="56" y1="1340" x2="1024" y2="1340" stroke="#d8dee9" stroke-width="2"/>
  ${t({ x: 56, y: 1384, text: '投递前以官网/招聘平台最新发布为准', size: 24, weight: 600, fill: '#667085' })}
  ${t({ x: 1024, y: 1384, text: page, size: 24, weight: 800, fill: '#17212f', anchor: 'end' })}`;
}

function companyCard({ x, y, name, meta, desc, tag, accent }) {
  return `
  <g filter="url(#shadow)">
    ${rect({ x, y, w: 464, h: 192, r: 26, fill: '#ffffff' })}
  </g>
  ${rect({ x, y, w: 9, h: 192, r: 5, fill: accent })}
  ${t({ x: x + 32, y: y + 52, text: name, size: 38, weight: 900, fill: '#151f2e' })}
  ${t({ x: x + 32, y: y + 88, text: meta, size: 23, weight: 700, fill: accent })}
  ${t({ x: x + 32, y: y + 126, text: desc, size: 24, weight: 500, fill: '#4b5565' })}
  ${pill(x + 292, y + 123, tag, accent, '#fff', 132)}
  `;
}

function cover() {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  ${bg('2026校招 / 实习 / AI岗位')}
  ${pill(56, 114, '5月下旬还来得及', '#17212f', '#fff', 292)}
  ${pill(372, 114, '关窗倒计时', '#ff5a3c', '#fff', 188)}
  ${t({ x: 58, y: 272, text: ['本周最值得投的', '6 家公司'], size: 96, weight: 950, fill: '#111827', lh: 1.05 })}
  ${t({ x: 60, y: 504, text: ['字节 / 小米 5月31日关窗', '具身智能、AI实习机会集中释放'], size: 34, weight: 700, fill: '#344054', lh: 1.35 })}
  <g transform="translate(62 650)">
    <rect x="0" y="0" width="956" height="498" rx="34" fill="#ffffff" filter="url(#shadow)"/>
    <path d="M0 78 H956" stroke="#eef1f6" stroke-width="2"/>
    ${t({ x: 38, y: 52, text: '这周重点关注', size: 29, weight: 900, fill: '#17212f' })}
    ${['字节跳动', '小米', '宇树科技', '华为具身智能', '银河通用机器人', '万兴科技'].map((name, i) => {
      const x = 38 + (i % 2) * 448;
      const y = 120 + Math.floor(i / 2) * 116;
      const colors = ['#ff5630', '#f59e0b', '#12b76a', '#1264ff', '#7c3aed', '#e31b54'];
      const metas = ['5000+ offer', 'AI人才专项', '机器人高薪岗', '持续放岗', '具身大模型', '暑期实习700岗'];
      return `
      <g>
        <circle cx="${x + 26}" cy="${y + 2}" r="26" fill="${colors[i]}" opacity="0.14"/>
        <text x="${x + 26}" y="${y + 12}" font-family="${font}" font-size="25" font-weight="900" fill="${colors[i]}" text-anchor="middle">${i + 1}</text>
        ${t({ x: x + 68, y: y - 4, text: name, size: 31, weight: 900, fill: '#111827' })}
        ${t({ x: x + 68, y: y + 36, text: metas[i], size: 23, weight: 700, fill: '#667085' })}
      </g>`;
    }).join('')}
  </g>
  <g transform="translate(62 1190)">
    ${pill(0, 0, '周末花 1 小时', '#1264ff', '#fff', 212)}
    ${pill(232, 0, '能投立刻投', '#12a184', '#fff', 194)}
    ${pill(446, 0, '别等招满关窗', '#ff5a3c', '#fff', 246)}
  </g>
  ${footer('1 / 4')}
  </svg>`;
}

function page2() {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  ${bg('临近截止的大厂')}
  ${t({ x: 56, y: 158, text: '5月31日关窗', size: 78, weight: 950, fill: '#111827' })}
  ${t({ x: 58, y: 224, text: '字节跳动 + 小米，都是本周优先级最高', size: 32, weight: 700, fill: '#475467' })}
  <g transform="translate(56 300)">
    ${rect({ x: 0, y: 0, w: 968, h: 428, r: 34, fill: '#ffffff' })}
    <rect x="0" y="0" width="968" height="92" rx="34" fill="#fff1ed"/>
    ${t({ x: 34, y: 62, text: '① 字节跳动', size: 42, weight: 950, fill: '#d92d20' })}
    ${pill(720, 25, '只剩9天', '#ff5630', '#fff', 174)}
    ${t({ x: 42, y: 150, text: '5000+ 校招 offer', size: 56, weight: 950, fill: '#111827' })}
    ${t({ x: 42, y: 214, text: ['研发、产品、运营、设计等八大职类全开', '每人两次投递机会，招聘体量断层领先'], size: 30, weight: 600, fill: '#475467', lh: 1.36 })}
    ${pill(42, 328, '校招主战场', '#17212f', '#fff', 194)}
    ${pill(260, 328, '5月31截止', '#ff5630', '#fff', 188)}
  </g>
  <g transform="translate(56 772)">
    ${rect({ x: 0, y: 0, w: 968, h: 428, r: 34, fill: '#ffffff' })}
    <rect x="0" y="0" width="968" height="92" rx="34" fill="#fff7dc"/>
    ${t({ x: 34, y: 62, text: '② 小米', size: 42, weight: 950, fill: '#b54708' })}
    ${pill(720, 25, '同日关窗', '#f79009', '#fff', 174)}
    ${t({ x: 42, y: 150, text: '16大职类 + AI专项', size: 56, weight: 950, fill: '#111827' })}
    ${t({ x: 42, y: 214, text: ['春招职类全开，AI人才专项计划启动', '造车 + AI 双线并进，算法/嵌入式/硬件值得冲'], size: 30, weight: 600, fill: '#475467', lh: 1.36 })}
    ${pill(42, 328, '算法方向', '#1264ff', '#fff', 166)}
    ${pill(232, 328, '嵌入式/硬件', '#12a184', '#fff', 220)}
    ${pill(476, 328, '5月31截止', '#f79009', '#fff', 188)}
  </g>
  ${footer('2 / 4')}
  </svg>`;
}

function robotIcon(x, y, color) {
  return `<g transform="translate(${x} ${y})">
    <rect x="0" y="18" width="92" height="74" rx="22" fill="${color}" opacity="0.13"/>
    <rect x="14" y="0" width="64" height="58" rx="20" fill="${color}"/>
    <circle cx="34" cy="29" r="6" fill="#fff"/>
    <circle cx="58" cy="29" r="6" fill="#fff"/>
    <path d="M34 46 Q46 54 58 46" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round"/>
    <line x1="46" y1="0" x2="46" y2="-18" stroke="${color}" stroke-width="7" stroke-linecap="round"/>
    <circle cx="46" cy="-25" r="8" fill="${color}"/>
  </g>`;
}

function page3() {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  ${bg('具身智能 / 机器人方向')}
  ${t({ x: 56, y: 150, text: ['今年最热赛道：', '具身智能'], size: 72, weight: 950, fill: '#111827', lh: 1.08 })}
  ${t({ x: 58, y: 322, text: '算法、机械、自动化、嵌入式、机器人方向重点看', size: 31, weight: 700, fill: '#475467' })}
  <g transform="translate(56 400)">
    ${companyCard({ x: 0, y: 0, name: '③ 宇树科技', meta: '100个岗位在招', desc: '算法工程师 25K-50K·13薪', tag: '杭/沪', accent: '#12a184' })}
    ${robotIcon(340, 58, '#12a184')}
    ${companyCard({ x: 504, y: 0, name: '④ 华为具身智能', meta: '大量招人中', desc: '具身执行 / 大模型规划 / Agent', tag: '落地', accent: '#1264ff' })}
    ${robotIcon(844, 58, '#1264ff')}
    ${companyCard({ x: 0, y: 244, name: '⑤ 银河通用机器人', meta: '面向26届应届', desc: '具身大模型算法方向', tag: '前沿', accent: '#7c3aed' })}
    ${robotIcon(340, 302, '#7c3aed')}
    <g filter="url(#shadow)">
      ${rect({ x: 504, y: 244, w: 464, h: 192, r: 26, fill: '#111827' })}
    </g>
    ${t({ x: 536, y: 304, text: '赛道信号', size: 38, weight: 950, fill: '#ffffff' })}
    ${t({ x: 536, y: 358, text: ['具身智能招聘需求', '同比飙升 215%'], size: 31, weight: 800, fill: '#d9f99d', lh: 1.35 })}
  </g>
  <g transform="translate(56 920)">
    ${rect({ x: 0, y: 0, w: 968, h: 290, r: 34, fill: '#ffffff' })}
    ${t({ x: 38, y: 70, text: '适合谁投？', size: 44, weight: 950, fill: '#111827' })}
    ${[
      ['计算机 / AI：大模型、规划、Agent、算法工程'],
      ['自动化 / 机械：运动控制、机器人结构、执行系统'],
      ['电子 / 嵌入式：传感器、硬件、系统联调']
    ].map((line, i) => `${pill(38, 108 + i * 58, `${i + 1}`, ['#1264ff', '#12a184', '#7c3aed'][i], '#fff', 58)}${t({ x: 116, y: 148 + i * 58, text: line[0], size: 29, weight: 700, fill: '#344054' })}`).join('')}
  </g>
  ${footer('3 / 4')}
  </svg>`;
}

function page4() {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  ${bg('暑期实习 / 行动清单')}
  ${t({ x: 56, y: 155, text: '27届及以后看这里', size: 68, weight: 950, fill: '#111827' })}
  ${t({ x: 58, y: 220, text: '万兴科技暑期实习 700 岗，近半数与 AI 相关', size: 32, weight: 700, fill: '#475467' })}
  <g transform="translate(56 304)">
    ${rect({ x: 0, y: 0, w: 968, h: 388, r: 34, fill: '#ffffff' })}
    <rect x="0" y="0" width="968" height="116" rx="34" fill="#ffe8ef"/>
    ${t({ x: 42, y: 75, text: '⑥ 万兴科技', size: 48, weight: 950, fill: '#c01048' })}
    ${pill(724, 30, '暑期实习', '#e31b54', '#fff', 178)}
    ${t({ x: 42, y: 176, text: '700 个岗位', size: 72, weight: 950, fill: '#111827' })}
    ${t({ x: 42, y: 250, text: ['AI产品 / AI研发 / AI创意设计', '长沙、深圳、北京可选；最高月薪1万 + 房补餐补'], size: 30, weight: 650, fill: '#475467', lh: 1.38 })}
    ${pill(42, 320, '最快两天拿offer', '#17212f', '#fff', 250)}
  </g>
  <g transform="translate(56 750)">
    ${rect({ x: 0, y: 0, w: 968, h: 456, r: 34, fill: '#ffffff' })}
    ${t({ x: 42, y: 72, text: '周末 1 小时投递清单', size: 44, weight: 950, fill: '#111827' })}
    ${[
      ['打开官网/招聘平台', '先投 5月31 截止的字节、小米'],
      ['简历改关键词', 'AI、算法、嵌入式、机器人项目写清楚'],
      ['同类岗位连投', '具身智能岗位别只盯一个平台'],
      ['保存投递记录', '公司、岗位、日期、进度单独建表']
    ].map((item, i) => {
      const y = 124 + i * 78;
      const colors = ['#ff5630', '#f79009', '#12a184', '#1264ff'];
      return `<g>
        <circle cx="58" cy="${y}" r="28" fill="${colors[i]}" opacity="0.14"/>
        <text x="58" y="${y + 10}" font-family="${font}" font-size="25" font-weight="950" fill="${colors[i]}" text-anchor="middle">${i + 1}</text>
        ${t({ x: 104, y: y - 8, text: item[0], size: 31, weight: 900, fill: '#111827' })}
        ${t({ x: 104, y: y + 31, text: item[1], size: 25, weight: 600, fill: '#667085' })}
      </g>`;
    }).join('')}
  </g>
  <g transform="translate(56 1242)">
    ${pill(0, 0, '招满就关', '#ff5630', '#fff', 166)}
    ${pill(186, 0, '别卡线', '#17212f', '#fff', 142)}
    ${pill(348, 0, '今天先投一轮', '#1264ff', '#fff', 220)}
  </g>
  ${footer('4 / 4')}
  </svg>`;
}

const pages = [
  ['01-cover.svg', cover()],
  ['02-bytedance-xiaomi.svg', page2()],
  ['03-robotics-ai.svg', page3()],
  ['04-internship-checklist.svg', page4()],
];

for (const [name, svg] of pages) {
  fs.writeFileSync(path.join(outDir, name), svg, 'utf8');
}

console.log(`Wrote ${pages.length} SVG files to ${outDir}`);
