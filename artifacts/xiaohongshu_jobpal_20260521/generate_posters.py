from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont


OUT = Path(__file__).resolve().parent
W, H = 1080, 1440
M = 64

FONT_PATHS = [
    "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc",
    "/System/Library/Fonts/Hiragino Sans GB.ttc",
    "/System/Library/Fonts/STHeiti Medium.ttc",
]
FONT_REG = next(p for p in FONT_PATHS if Path(p).exists())


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    if "PingFang.ttc" in FONT_REG:
        return ImageFont.truetype(FONT_REG, size=size, index=8 if bold else 3)
    if "Hiragino" in FONT_REG:
        return ImageFont.truetype(FONT_REG, size=size, index=1 if bold else 0)
    return ImageFont.truetype(FONT_REG, size=size)


F_META = font(22, True)
F_NOTE = font(23)
F_NOTE_B = font(23, True)
F_BODY = font(28)
F_BODY_B = font(28, True)
F_H3 = font(34, True)
F_H2 = font(50, True)
F_TITLE = font(72, True)
F_HUGE = font(96, True)

INK = (24, 30, 43)
SUB = (82, 92, 112)
LIGHT = (119, 129, 148)
PAPER = (255, 252, 246)
RED = (238, 61, 58)
BLUE = (31, 101, 255)
GREEN = (16, 154, 111)
AMBER = (246, 166, 36)
PURPLE = (112, 86, 226)
LINE = (222, 228, 238)
DARK = (24, 34, 54)


def measure(draw: ImageDraw.ImageDraw, value: str, fnt: ImageFont.FreeTypeFont) -> tuple[int, int]:
    box = draw.textbbox((0, 0), value, font=fnt)
    return box[2] - box[0], box[3] - box[1]


def rounded(draw: ImageDraw.ImageDraw, box, radius: int, fill, outline=None, width: int = 1) -> None:
    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=width)


def fit_font(draw: ImageDraw.ImageDraw, value: str, max_w: int, start: int, bold: bool = False, min_size: int = 16):
    size = start
    while size >= min_size:
        fnt = font(size, bold)
        if measure(draw, value, fnt)[0] <= max_w:
            return fnt
        size -= 1
    return font(min_size, bold)


def wrap(draw: ImageDraw.ImageDraw, value: str, fnt: ImageFont.FreeTypeFont, max_w: int) -> list[str]:
    lines: list[str] = []
    for para in value.split("\n"):
        cur = ""
        for ch in para:
            trial = cur + ch
            if cur and measure(draw, trial, fnt)[0] > max_w:
                lines.append(cur)
                cur = ch
            else:
                cur = trial
        if cur:
            lines.append(cur)
    return lines


def draw_text(
    draw: ImageDraw.ImageDraw,
    xy,
    value: str,
    fnt: ImageFont.FreeTypeFont,
    fill=INK,
    max_w: int | None = None,
    gap: int = 7,
) -> int:
    x, y = xy
    if max_w is None:
        draw.text((x, y), value, font=fnt, fill=fill)
        return y + fnt.size
    for line in wrap(draw, value, fnt, max_w):
        draw.text((x, y), line, font=fnt, fill=fill)
        y += fnt.size + gap
    return y


def bg(accent=RED) -> Image.Image:
    top = (255, 250, 242)
    bottom = (241, 247, 255)
    img = Image.new("RGBA", (W, H), top + (255,))
    px = img.load()
    for y in range(H):
        t = y / (H - 1)
        for x in range(W):
            p = min(1.0, t * 0.9 + x / (W - 1) * 0.1)
            px[x, y] = tuple(int(top[i] * (1 - p) + bottom[i] * p) for i in range(3)) + (255,)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, W, 18), fill=accent)
    d.rectangle((0, H - 18, W, H), fill=DARK)
    return img


def shadow(img: Image.Image, box, radius=26, fill=(255, 255, 255)) -> None:
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x1, y1, x2, y2 = box
    d.rounded_rectangle((x1 + 7, y1 + 10, x2 + 7, y2 + 10), radius=radius, fill=(18, 28, 48, 28))
    layer = layer.filter(ImageFilter.GaussianBlur(16))
    img.alpha_composite(layer)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(box, radius=radius, fill=fill)


def pill(draw: ImageDraw.ImageDraw, x: int, y: int, value: str, fill, fg=(255, 255, 255), pad_x=17) -> int:
    tw, th = measure(draw, value, F_META)
    h = th + 20
    rounded(draw, (x, y, x + tw + pad_x * 2, y + h), h // 2, fill=fill)
    draw.text((x + pad_x, y + 9), value, font=F_META, fill=fg)
    return x + tw + pad_x * 2


def header(draw: ImageDraw.ImageDraw, page: int, title: str, subtitle: str, accent=RED) -> int:
    pill(draw, M, 48, "JobPal 招聘情报", accent)
    draw.text((W - M - 72, 50), f"{page:02d}/06", font=F_META, fill=accent)
    draw.text((M, 118), title, font=F_H2, fill=INK)
    return draw_text(draw, (M, 185), subtitle, F_BODY, SUB, W - 2 * M, 7) + 22


def footer(draw: ImageDraw.ImageDraw) -> None:
    draw.text((M, H - 74), "岗位会动态关闭，投递前以官网/招聘平台页面为准", font=F_NOTE, fill=LIGHT)
    draw.text((W - M - 92, H - 74), "@JobPal", font=F_NOTE_B, fill=RED)


def draw_marker(draw: ImageDraw.ImageDraw, box, label: str, value: str, accent) -> None:
    x1, y1, x2, y2 = box
    rounded(draw, box, 22, fill=(255, 255, 255))
    draw.text((x1 + 24, y1 + 22), label, font=F_NOTE_B, fill=SUB)
    fnt = fit_font(draw, value, x2 - x1 - 48, 42, True)
    draw.text((x1 + 24, y1 + 62), value, font=fnt, fill=accent)


def cover() -> None:
    img = bg(RED)
    d = ImageDraw.Draw(img)
    pill(d, M, 64, "2026届 · 暑期实习", RED, pad_x=24)
    d.text((M, 152), "5月还能投", font=F_HUGE, fill=INK)
    d.text((M, 262), "不是玄学", font=F_HUGE, fill=INK)
    draw_text(d, (M, 386), "我把还在招的方向拆成 4 类：AI大厂、具身智能、硬科技制造、央国企/非技术。", F_H3, SUB, W - 2 * M, 10)

    shadow(img, (M, 560, W - M, 1012), 32, PAPER)
    d = ImageDraw.Draw(img)
    d.text((M + 32, 594), "先看这一页，判断你该投哪类", font=F_H3, fill=INK)
    matrix = [
        ("AI/大厂", "算法、工程、产品、运营", BLUE),
        ("具身智能", "机器人、自动化、机械、嵌入式", GREEN),
        ("硬科技", "硬件、软件、供应链、研发", AMBER),
        ("央国企", "电气、计算机、自动化", PURPLE),
    ]
    for i, (name, desc, color) in enumerate(matrix):
        y = 666 + i * 78
        rounded(d, (M + 32, y, M + 180, y + 52), 15, fill=color)
        f = fit_font(d, name, 118, 25, True)
        tw, th = measure(d, name, f)
        d.text((M + 106 - tw / 2, y + 26 - th / 2 - 1), name, font=f, fill=(255, 255, 255))
        d.text((M + 208, y + 8), desc, font=F_BODY_B, fill=INK)

    draw_marker(d, (M, 1068, M + 294, 1195), "窗口期", "最后10-15天", RED)
    draw_marker(d, (M + 322, 1068, M + 616, 1195), "动作", "今天先投", BLUE)
    draw_marker(d, (M + 644, 1068, W - M, 1195), "策略", "不只收藏", GREEN)

    rounded(d, (M, 1232, W - M, 1314), 24, fill=DARK)
    d.text((M + 26, 1255), "这组图按“能直接照着投”的标准重排", font=F_BODY_B, fill=(255, 234, 188))
    footer(d)
    img.save(OUT / "01_cover.png")


def table_header(draw, x, y, widths, labels, accent):
    rounded(draw, (x, y, x + sum(widths), y + 50), 16, fill=accent)
    cur = x
    for w, label in zip(widths, labels):
        draw.text((cur + 14, y + 14), label, font=F_META, fill=(255, 255, 255))
        cur += w


def table_row(draw, x, y, widths, values, color=INK, fill=(255, 255, 255), height=92):
    rounded(draw, (x, y, x + sum(widths), y + height), 16, fill=fill)
    cur = x
    for idx, (w, value) in enumerate(zip(widths, values)):
        fnt = F_BODY_B if idx == 0 else F_NOTE
        fill_color = color if idx == 0 else SUB
        draw_text(draw, (cur + 14, y + 15), value, fnt, fill_color, w - 24, 3)
        if idx < len(widths) - 1:
            draw.line((cur + w, y + 15, cur + w, y + height - 15), fill=LINE, width=1)
        cur += w


def timeline() -> None:
    img = bg(BLUE)
    d = ImageDraw.Draw(img)
    header(d, 2, "为什么 5 月还有机会", "这不是“捡漏鸡汤”，而是招聘批次的时间差。", BLUE)
    widths = [170, 270, 410]
    x = M
    y = 315
    table_header(d, x, y, widths, ["时间", "状态", "你该做什么"], BLUE)
    rows = [
        ("3-4月", "主批最挤", "大部分同学集中投递，竞争峰值最高"),
        ("5月中下旬", "补录/剩余批次", "盯官网和公众号，看到匹配岗位直接投"),
        ("6月", "选择变少", "更多是零散日常岗，暑期项目关闭加速"),
        ("7-8月", "多数通道已关", "这时再找，大厂暑期实习往往错过"),
    ]
    for i, row in enumerate(rows):
        table_row(d, x, y + 64 + i * 106, widths, row, RED if i == 1 else INK, height=86)

    shadow(img, (M, 830, W - M, 1186), 28, PAPER)
    d = ImageDraw.Draw(img)
    d.text((M + 30, 862), "5月下旬的真实优势", font=F_H3, fill=INK)
    bullets = [
        "三四月拿 offer 的人开始挑，部分坑位会回流",
        "公司不会等你准备完，招满就提前关入口",
        "越到后面，投递速度比“再优化两天”更重要",
        "每天 30 分钟刷新目标公司，比周末集中刷更稳",
    ]
    for i, item in enumerate(bullets):
        yy = 930 + i * 56
        d.ellipse((M + 34, yy + 8, M + 48, yy + 22), fill=RED if i == 1 else BLUE)
        d.text((M + 66, yy), item, font=F_BODY_B, fill=INK)
    footer(d)
    img.save(OUT / "02_timeline.png")


def ai_bigtech() -> None:
    img = bg(BLUE)
    d = ImageDraw.Draw(img)
    header(d, 3, "AI/大厂优先看这些", "把岗位按“方向+适合人群”列出来，别只看公司名。", BLUE)
    widths = [190, 280, 380]
    x = M
    y = 306
    table_header(d, x, y, widths, ["公司/团队", "方向", "适合人群"], BLUE)
    rows = [
        ("字节 Seed", "基础大模型\n视觉/语音/具身", "AI、算法、工程研究生优先看"),
        ("百度暑期", "技术/产品/运营", "2027届，想进大厂项目制实习"),
        ("MiniMax", "算法/工程/产品", "想进 AI 创业公司，更贴近业务"),
        ("大厂补录", "官网/公众号动态", "没投主批的人，先抢面试机会"),
    ]
    for i, row in enumerate(rows):
        table_row(d, x, y + 64 + i * 132, widths, row, [BLUE, RED, PURPLE, GREEN][i], height=112)

    rounded(d, (M, 930, W - M, 1048), 26, fill=DARK)
    d.text((M + 28, 962), "投递顺序", font=F_H3, fill=(255, 255, 255))
    d.text((M + 190, 968), "先高匹配，再高含金量，最后补同类岗位", font=F_BODY_B, fill=(255, 232, 184))

    shadow(img, (M, 1088, W - M, 1254), 26, PAPER)
    d = ImageDraw.Draw(img)
    d.text((M + 28, 1118), "简历关键词", font=F_H3, fill=INK)
    draw_text(d, (M + 28, 1172), "AI岗突出：模型训练、评测、RAG、Agent、CV/NLP、工程化、论文/竞赛/项目链接。", F_BODY_B, SUB, W - 2 * M - 56, 6)
    footer(d)
    img.save(OUT / "03_ai_bigtech.png")


def robotics() -> None:
    img = bg(GREEN)
    d = ImageDraw.Draw(img)
    header(d, 4, "具身智能/机器人清单", "今年最值得单独拆出来看的方向，专业匹配度很关键。", GREEN)
    widths = [184, 366, 300]
    x = M
    y = 292
    table_header(d, x, y, widths, ["公司", "在招方向", "重点看点"], GREEN)
    rows = [
        ("华为", "具身执行\n大模型规划/Agent", "BOSS直聘+官网"),
        ("宇树科技", "算法工程师实习", "上海/杭州\n25K-50K"),
        ("星动纪元", "具身大模型\n运动控制/嵌入式", "校招开实习通道"),
        ("越疆机器人", "算法研究员方向", "上市机器人公司"),
        ("小鹏汽车", "具身智能仿真算法", "探索者计划"),
    ]
    colors = [GREEN, RED, BLUE, PURPLE, AMBER]
    for i, row in enumerate(rows):
        table_row(d, x, y + 64 + i * 118, widths, row, colors[i], height=98)

    shadow(img, (M, 970, W - M, 1236), 28, PAPER)
    d = ImageDraw.Draw(img)
    d.text((M + 30, 1000), "谁最该投？", font=F_H3, fill=INK)
    tags = ["自动化", "机器人", "计算机", "机械", "嵌入式", "控制", "仿真", "算法"]
    cx, cy = M + 30, 1062
    for tag in tags:
        tw, th = measure(d, tag, F_BODY_B)
        if cx + tw + 44 > W - M - 30:
            cx = M + 30
            cy += 58
        rounded(d, (cx, cy, cx + tw + 34, cy + 42), 20, fill=(229, 248, 241))
        d.text((cx + 17, cy + 9), tag, font=F_BODY_B, fill=GREEN)
        cx += tw + 48
    d.text((M + 30, 1185), "如果项目里有机器人/控制/仿真/嵌入式经验，5月下旬仍值得冲。", font=F_NOTE_B, fill=SUB)
    footer(d)
    img.save(OUT / "04_robotics.png")


def nontech() -> None:
    img = bg(AMBER)
    d = ImageDraw.Draw(img)
    header(d, 5, "非纯技术也有入口", "别只盯算法岗。制造业、硬件、供应链、产品运营也在补人。", AMBER)
    widths = [190, 330, 330]
    x = M
    y = 300
    table_header(d, x, y, widths, ["企业", "项目/状态", "覆盖方向"], AMBER)
    rows = [
        ("韶音科技", "寻星计划暑期实习", "硬件/软件/营销/供应链"),
        ("维谛技术", "暑期研发实习启动", "研发、工程相关方向"),
        ("南网数字", "央国企暑期实习", "电气/计算机/自动化"),
        ("小天才", "暑期实习同步启动", "研发/产品"),
        ("欧普照明", "补录到5月30日", "AI开发等方向"),
    ]
    colors = [RED, BLUE, GREEN, PURPLE, AMBER]
    for i, row in enumerate(rows):
        table_row(d, x, y + 64 + i * 112, widths, row, colors[i], height=92)

    rounded(d, (M, 930, W - M, 1056), 26, fill=DARK)
    d.text((M + 28, 960), "判断值不值得投", font=F_H3, fill=(255, 255, 255))
    d.text((M + 28, 1012), "看转正率、业务稳定性、岗位对口度，不只看名字响不响。", font=F_BODY_B, fill=(255, 232, 184))

    shadow(img, (M, 1092, W - M, 1248), 26, PAPER)
    d = ImageDraw.Draw(img)
    d.text((M + 28, 1124), "非技术简历重点", font=F_H3, fill=INK)
    draw_text(d, (M + 28, 1178), "写清楚：项目结果、数据指标、跨部门协作、工具能力、行业理解。", F_BODY_B, SUB, W - 2 * M - 56, 6)
    footer(d)
    img.save(OUT / "05_nontech.png")


def action() -> None:
    img = bg(RED)
    d = ImageDraw.Draw(img)
    header(d, 6, "照着做：30分钟投递法", "给今晚就能执行的流程，不等周末、不等简历完美。", RED)
    steps = [
        ("0-5 min", "列目标", "写下 10 家公司：3个大厂、3个AI/机器人、4个保底"),
        ("5-12 min", "找入口", "官网校招、招聘公众号、BOSS/牛客各查一次"),
        ("12-20 min", "筛岗位", "只保留专业/项目能解释清楚的岗位"),
        ("20-26 min", "改关键词", "按岗位 JD 改简历标题、技能、项目描述"),
        ("26-30 min", "立刻投", "记录截止时间和投递状态，明天继续刷新"),
    ]
    x = M
    y = 298
    for i, (time, title, desc) in enumerate(steps):
        h = 126
        rounded(d, (x, y, W - M, y + h), 26, fill=(255, 255, 255))
        color = RED if i in (0, 4) else [BLUE, GREEN, AMBER, PURPLE][i - 1]
        rounded(d, (x + 24, y + 28, x + 148, y + 78), 20, fill=color)
        f = fit_font(d, time, 100, 22, True)
        tw, th = measure(d, time, f)
        d.text((x + 86 - tw / 2, y + 53 - th / 2 - 1), time, font=f, fill=(255, 255, 255))
        d.text((x + 178, y + 24), title, font=F_H3, fill=INK)
        draw_text(d, (x + 178, y + 72), desc, F_NOTE_B, SUB, W - M - x - 210, 4)
        y += h + 22

    rounded(d, (M, 1118, W - M, 1264), 28, fill=DARK)
    d.text((M + 30, 1150), "今天的最低目标", font=F_H3, fill=(255, 255, 255))
    d.text((M + 30, 1204), "不要只收藏这篇，至少投出 1 个高匹配岗位。", font=F_BODY_B, fill=(255, 232, 184))
    footer(d)
    img.save(OUT / "06_action_checklist.png")


def contact_sheet() -> None:
    names = [
        "01_cover.png",
        "02_timeline.png",
        "03_ai_bigtech.png",
        "04_robotics.png",
        "05_nontech.png",
        "06_action_checklist.png",
    ]
    thumbs = [Image.open(OUT / name).convert("RGB").resize((270, 360), Image.Resampling.LANCZOS) for name in names]
    sheet = Image.new("RGB", (930, 810), (239, 243, 248))
    for i, im in enumerate(thumbs):
        x = 30 + (i % 3) * 300
        y = 30 + (i // 3) * 390
        sheet.paste(im, (x, y))
    sheet.save(OUT / "preview_contact_sheet.jpg", quality=92)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    cover()
    timeline()
    ai_bigtech()
    robotics()
    nontech()
    action()
    contact_sheet()


if __name__ == "__main__":
    main()
