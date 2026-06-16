from __future__ import annotations

from pathlib import Path
from typing import Iterable

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUTPUT_DIR = ROOT / "artifacts/appstore_jobpal_20260520"
ICON_PATH = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT_PATH = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

WIDTH = 1320
HEIGHT = 2868


POSTERS = [
    {
        "filename": "01_cover.png",
        "kicker": "JOBPAL FOR GRADUATES",
        "title": "应届生求职\n不再靠表格硬撑",
        "subtitle": "从投递、面试到复盘，一套流程管清楚",
        "screenshot": SCREENSHOT_DIR / "首页.jpg",
        "accent": "#2563EB",
        "accent_2": "#36C26D",
        "panel": "#EEF5FF",
        "chips": ["投递进度", "面试安排", "数据复盘"],
        "caption": "适合校招、实习、毕业第一份工作",
        "phone": {"x": 440, "y": 780, "w": 690, "h": 1498, "rotate": -2},
        "float": [
            {"text": "今日面试", "value": "2 场", "x": 96, "y": 1605, "w": 360},
            {"text": "流程状态", "value": "一眼看清", "x": 760, "y": 2280, "w": 380},
        ],
    },
    {
        "filename": "02_discover.png",
        "kicker": "SMART JOB DISCOVERY",
        "title": "先找到值得投的岗位",
        "subtitle": "按城市、经验、学历和匹配度筛选机会",
        "screenshot": SCREENSHOT_DIR / "发现职位.png",
        "accent": "#2F80ED",
        "accent_2": "#FF9F2E",
        "panel": "#F1F7FF",
        "chips": ["智能匹配", "城市筛选", "官网直达"],
        "caption": "减少无效投递，把时间留给更合适的机会",
        "phone": {"x": 162, "y": 815, "w": 690, "h": 1498, "rotate": 2},
        "float": [
            {"text": "匹配标签", "value": "城市 / 学历 / 经验", "x": 770, "y": 1325, "w": 438},
            {"text": "岗位来源", "value": "官网 · 国聘 · 平台", "x": 785, "y": 1728, "w": 410},
        ],
    },
    {
        "filename": "03_ai_resume.png",
        "kicker": "AI RESUME ASSISTANT",
        "title": "AI 简历助手\n帮你改到能投",
        "subtitle": "结合目标岗位，生成更清晰的岗位定向简历",
        "screenshot": SCREENSHOT_DIR / "AI简历助手.png",
        "accent": "#8B5CF6",
        "accent_2": "#EC4899",
        "panel": "#F7F1FF",
        "chips": ["岗位定向", "结构优化", "一键生成"],
        "caption": "不是套模板，是按你的职业档案和岗位要求改",
        "phone": {"x": 470, "y": 760, "w": 682, "h": 1480, "rotate": -3},
        "float": [
            {"text": "预计耗时", "value": "30-60 秒", "x": 95, "y": 1430, "w": 360},
            {"text": "优化方向", "value": "经历表达更聚焦", "x": 720, "y": 2240, "w": 430},
        ],
    },
    {
        "filename": "04_job_detail.png",
        "kicker": "APPLICATION TRACKING",
        "title": "每个岗位\n都能单独跟进",
        "subtitle": "进度、地点、薪资、面试记录放在同一页",
        "screenshot": SCREENSHOT_DIR / "职位详情.png",
        "accent": "#10B981",
        "accent_2": "#3B82F6",
        "panel": "#F0FBF5",
        "chips": ["状态更新", "面试记录", "信息归档"],
        "caption": "面试越多，越需要一个清楚的岗位档案",
        "phone": {"x": 120, "y": 815, "w": 700, "h": 1520, "rotate": 2},
        "float": [
            {"text": "申请进度", "value": "面试 1 → 录用", "x": 750, "y": 1325, "w": 410},
            {"text": "岗位信息", "value": "薪资 / 地点 / 日期", "x": 760, "y": 1746, "w": 405},
        ],
    },
    {
        "filename": "05_calendar.png",
        "kicker": "INTERVIEW CALENDAR",
        "title": "面试安排\n不会再撞车",
        "subtitle": "用日历管理关键节点，提前看到每一天的安排",
        "screenshot": SCREENSHOT_DIR / "面试日历.jpg",
        "accent": "#0EA5E9",
        "accent_2": "#22C55E",
        "panel": "#ECF9FF",
        "chips": ["日历视图", "面试提醒", "时间线"],
        "caption": "视频面、现场面、复试终面，都按时间收好",
        "phone": {"x": 445, "y": 780, "w": 690, "h": 1498, "rotate": -2},
        "float": [
            {"text": "今日面试", "value": "PWC · 视频面试", "x": 92, "y": 1530, "w": 410},
            {"text": "提醒状态", "value": "已安排", "x": 775, "y": 2240, "w": 340},
        ],
    },
    {
        "filename": "06_analysis.png",
        "kicker": "JOB SEARCH INSIGHTS",
        "title": "别只觉得很忙\n要看清卡点在哪",
        "subtitle": "用数据复盘投递、反馈、面试到 offer 的转化",
        "screenshot": SCREENSHOT_DIR / "求职分析.png",
        "accent": "#6366F1",
        "accent_2": "#F59E0B",
        "panel": "#F4F5FF",
        "chips": ["求职活跃度", "漏斗转化", "周期复盘"],
        "caption": "下一轮投递，靠数据调整策略",
        "phone": {"x": 120, "y": 810, "w": 700, "h": 1520, "rotate": 2},
        "float": [
            {"text": "活跃度", "value": "100 分", "x": 760, "y": 1280, "w": 340},
            {"text": "漏斗复盘", "value": "哪里掉队一眼看见", "x": 735, "y": 1710, "w": 448},
        ],
    },
    {
        "filename": "07_profile.png",
        "kicker": "CAREER PROFILE",
        "title": "职业档案越完整\nAI 越懂怎么帮你",
        "subtitle": "教育、项目、技能和经历沉淀为你的求职底座",
        "screenshot": SCREENSHOT_DIR / "职业档案.png",
        "accent": "#F97316",
        "accent_2": "#2563EB",
        "panel": "#FFF7ED",
        "chips": ["职业档案", "技能标签", "经历沉淀"],
        "caption": "从第一份简历开始，把求职资产慢慢积累起来",
        "phone": {"x": 450, "y": 800, "w": 690, "h": 1498, "rotate": -2},
        "float": [
            {"text": "档案维度", "value": "教育 · 项目 · 技能", "x": 100, "y": 1450, "w": 410},
            {"text": "AI 匹配", "value": "信息越全越精准", "x": 735, "y": 2250, "w": 420},
        ],
    },
]


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.strip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT_PATH), size=size, index=1 if bold else 0)


def text_w(draw: ImageDraw.ImageDraw, text: str, fnt: ImageFont.FreeTypeFont) -> int:
    box = draw.textbbox((0, 0), text, font=fnt)
    return box[2] - box[0]


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size[0], size[1]), radius=radius, fill=255)
    return mask


def fit_cover(img: Image.Image, size: tuple[int, int], crop_top_bias: float = 0.0) -> Image.Image:
    src_ratio = img.width / img.height
    dst_ratio = size[0] / size[1]
    if src_ratio > dst_ratio:
        new_h = size[1]
        new_w = round(new_h * src_ratio)
    else:
        new_w = size[0]
        new_h = round(new_w / src_ratio)

    resized = img.resize((new_w, new_h), Image.Resampling.LANCZOS)
    left = max(0, (new_w - size[0]) // 2)
    extra_h = max(0, new_h - size[1])
    top = int(extra_h * crop_top_bias)
    return resized.crop((left, top, left + size[0], top + size[1]))


def alpha_composite_rotated(base: Image.Image, layer: Image.Image, center: tuple[int, int], angle: float) -> None:
    rotated = layer.rotate(angle, expand=True, resample=Image.Resampling.BICUBIC)
    x = center[0] - rotated.width // 2
    y = center[1] - rotated.height // 2
    base.alpha_composite(rotated, (x, y))


def draw_soft_shadow(
    base: Image.Image,
    box: tuple[int, int, int, int],
    radius: int,
    blur: int,
    alpha: int,
    color: tuple[int, int, int] = (15, 23, 42),
) -> None:
    shadow = Image.new("RGBA", base.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle(box, radius=radius, fill=(*color, alpha))
    shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
    base.alpha_composite(shadow)


def make_gradient() -> Image.Image:
    top = (250, 252, 255)
    bottom = (239, 246, 255)
    img = Image.new("RGB", (WIDTH, HEIGHT))
    pix = img.load()
    for y in range(HEIGHT):
        t = y / (HEIGHT - 1)
        for x in range(WIDTH):
            side = abs((x / (WIDTH - 1)) - 0.5) * 0.14
            m = min(1.0, max(0.0, t * 0.82 + side))
            pix[x, y] = tuple(round(top[i] * (1 - m) + bottom[i] * m) for i in range(3))
    return img.convert("RGBA")


def draw_background(base: Image.Image, accent: str, panel_color: str) -> None:
    draw = ImageDraw.Draw(base)
    accent_rgb = hex_to_rgb(accent)
    panel_rgb = hex_to_rgb(panel_color)

    # Large rounded canvas, matching the reference style without copying it verbatim.
    draw_soft_shadow(base, (66, 245, WIDTH - 66, HEIGHT - 145), 104, 30, 30, color=(59, 130, 246))
    draw.rounded_rectangle((66, 235, WIDTH - 66, HEIGHT - 155), radius=104, fill=(*panel_rgb, 236), outline=(226, 232, 240, 210), width=2)

    grid = Image.new("RGBA", base.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    grid_color = (*accent_rgb, 28)
    for x in range(120, WIDTH, 150):
        gd.line((x, 285, x - 112, HEIGHT - 250), fill=grid_color, width=2)
    for y in range(350, HEIGHT - 170, 128):
        gd.line((70, y, WIDTH - 70, y), fill=grid_color, width=1)
    base.alpha_composite(grid)

    glow = Image.new("RGBA", base.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((-150, 820, 560, 1540), fill=(*accent_rgb, 54))
    gd.ellipse((850, 150, 1560, 820), fill=(255, 255, 255, 145))
    gd.ellipse((690, 1990, 1450, 2770), fill=(*accent_rgb, 40))
    glow = glow.filter(ImageFilter.GaussianBlur(95))
    base.alpha_composite(glow)


def wrap_cn(draw: ImageDraw.ImageDraw, text: str, fnt: ImageFont.FreeTypeFont, max_w: int) -> list[str]:
    lines: list[str] = []
    for raw in text.split("\n"):
        line = ""
        for ch in raw:
            trial = line + ch
            if line and text_w(draw, trial, fnt) > max_w:
                lines.append(line)
                line = ch
            else:
                line = trial
        if line:
            lines.append(line)
    return lines


def draw_multiline(draw: ImageDraw.ImageDraw, pos: tuple[int, int], lines: list[str], fnt: ImageFont.FreeTypeFont, fill, spacing: int) -> int:
    x, y = pos
    for line in lines:
        draw.text((x, y), line, font=fnt, fill=fill)
        y += fnt.size + spacing
    return y


def draw_chip(draw: ImageDraw.ImageDraw, x: int, y: int, text: str, accent: str, fnt: ImageFont.FreeTypeFont) -> int:
    rgb = hex_to_rgb(accent)
    pad_x = 24
    pad_y = 12
    tw = text_w(draw, text, fnt)
    h = fnt.size + pad_y * 2
    w = tw + pad_x * 2
    draw.rounded_rectangle((x, y, x + w, y + h), radius=h // 2, fill=rgb)
    draw.text((x + pad_x, y + pad_y - 1), text, font=fnt, fill=(255, 255, 255))
    return w


def make_phone(screenshot_path: Path, size: tuple[int, int], accent: str) -> Image.Image:
    w, h = size
    phone = Image.new("RGBA", (w + 52, h + 52), (0, 0, 0, 0))
    d = ImageDraw.Draw(phone)
    shell_box = (8, 8, w + 44, h + 44)
    d.rounded_rectangle(shell_box, radius=74, fill=(20, 24, 33, 255))
    d.rounded_rectangle((18, 18, w + 34, h + 34), radius=66, fill=(255, 255, 255, 255))

    screenshot = Image.open(screenshot_path).convert("RGBA")
    fitted = fit_cover(screenshot, (w, h), crop_top_bias=0.0)
    fitted.putalpha(rounded_mask((w, h), 54))
    phone.alpha_composite(fitted, (26, 26))

    # Minimal dynamic-island style detail for a sharper product-mockup feel.
    d.rounded_rectangle((w // 2 - 68, 38, w // 2 + 68, 66), radius=14, fill=(6, 8, 12, 225))
    rgb = hex_to_rgb(accent)
    d.ellipse((w // 2 + 44, 43, w // 2 + 58, 57), fill=(*rgb, 180))
    return phone


def draw_float_card(base: Image.Image, spec: dict, accent: str, accent_2: str) -> None:
    x = spec["x"]
    y = spec["y"]
    w = spec["w"]
    h = 164
    draw_soft_shadow(base, (x, y + 8, x + w, y + h + 8), 38, 24, 32)
    d = ImageDraw.Draw(base)
    d.rounded_rectangle((x, y, x + w, y + h), radius=38, fill=(255, 255, 255, 236), outline=(255, 255, 255, 230), width=2)
    rgb = hex_to_rgb(accent)
    rgb2 = hex_to_rgb(accent_2)
    d.rounded_rectangle((x + 28, y + 28, x + 88, y + 88), radius=22, fill=(*rgb, 30))
    d.ellipse((x + 45, y + 45, x + 71, y + 71), fill=(*rgb2, 220))
    d.text((x + 108, y + 28), spec["text"], font=font(28), fill=(100, 116, 139))
    d.text((x + 108, y + 76), spec["value"], font=font(34, True), fill=(15, 23, 42))


def draw_header(base: Image.Image, spec: dict) -> int:
    d = ImageDraw.Draw(base)
    accent = spec["accent"]
    accent_rgb = hex_to_rgb(accent)
    dark = (12, 18, 31)
    muted = (89, 101, 118)

    icon = Image.open(ICON_PATH).convert("RGBA").resize((58, 58), Image.Resampling.LANCZOS)
    base.alpha_composite(icon, (104, 86))
    d.text((178, 93), "JobPal", font=font(34, True), fill=dark)
    d.text((104, 188), spec["kicker"], font=font(25, True), fill=(*accent_rgb, 230))

    title_lines = wrap_cn(d, spec["title"], font(78, True), 760)
    y = draw_multiline(d, (104, 250), title_lines, font(78, True), dark, 12)

    subtitle_lines = wrap_cn(d, spec["subtitle"], font(36), 790)
    y = draw_multiline(d, (104, y + 28), subtitle_lines, font(36), muted, 12)

    chip_x = 104
    chip_y = y + 36
    for chip in spec["chips"]:
        chip_x += draw_chip(d, chip_x, chip_y, chip, accent, font(26, True)) + 16

    return chip_y + 70


def make_poster(spec: dict) -> Image.Image:
    base = make_gradient()
    draw_background(base, spec["accent"], spec["panel"])
    draw_header(base, spec)

    phone_spec = spec["phone"]
    phone = make_phone(spec["screenshot"], (phone_spec["w"], phone_spec["h"]), spec["accent"])
    cx = phone_spec["x"] + phone.width // 2
    cy = phone_spec["y"] + phone.height // 2

    shadow = Image.new("RGBA", base.size, (0, 0, 0, 0))
    shadow_phone = Image.new("RGBA", phone.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_phone)
    sd.rounded_rectangle((10, 10, phone.width - 10, phone.height - 10), radius=78, fill=(15, 23, 42, 70))
    shadow_phone = shadow_phone.filter(ImageFilter.GaussianBlur(30))
    alpha_composite_rotated(shadow, shadow_phone, (cx + 8, cy + 28), phone_spec["rotate"])
    base.alpha_composite(shadow)
    alpha_composite_rotated(base, phone, (cx, cy), phone_spec["rotate"])

    for float_spec in spec["float"]:
        draw_float_card(base, float_spec, spec["accent"], spec["accent_2"])

    d = ImageDraw.Draw(base)
    footer_y = 2542
    draw_soft_shadow(base, (106, footer_y + 8, WIDTH - 106, footer_y + 166), 44, 22, 24)
    d.rounded_rectangle((106, footer_y, WIDTH - 106, footer_y + 158), radius=44, fill=(255, 255, 255, 232))
    d.text((150, footer_y + 38), spec["caption"], font=font(34, True), fill=(17, 24, 39))
    d.rounded_rectangle((WIDTH - 318, footer_y + 42, WIDTH - 154, footer_y + 106), radius=32, fill=(*hex_to_rgb(spec["accent"]), 235))
    d.text((WIDTH - 283, footer_y + 55), "求职更稳", font=font(27, True), fill=(255, 255, 255))

    return base.convert("RGB")


def make_contact_sheet(paths: Iterable[Path]) -> None:
    paths = list(paths)
    thumb_w = 236
    thumb_h = 512
    sheet_w = 1830
    sheet_h = 1220
    sheet = Image.new("RGB", (sheet_w, sheet_h), (247, 250, 252))
    d = ImageDraw.Draw(sheet)
    d.text((54, 44), "JobPal App Store 宣传图预览", font=font(52, True), fill=(15, 23, 42))
    d.text((54, 112), "尺寸：1320 x 2868，符合 Apple 6.9 英寸竖屏截图规格之一", font=font(29), fill=(71, 85, 105))

    for idx, path in enumerate(paths):
        img = Image.open(path).convert("RGB")
        thumb = fit_cover(img, (thumb_w, thumb_h))
        row = idx // 4
        col = idx % 4
        x = 54 + col * 438
        y = 190 + row * 590
        sheet.paste(thumb, (x, y))
        d.rounded_rectangle((x - 2, y - 2, x + thumb_w + 2, y + thumb_h + 2), radius=12, outline=(203, 213, 225), width=2)
        d.text((x, y + thumb_h + 22), path.name, font=font(24), fill=(71, 85, 105))

    sheet.save(OUTPUT_DIR / "preview_contact_sheet.jpg", quality=95)


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    generated: list[Path] = []
    for spec in POSTERS:
        poster = make_poster(spec)
        out_path = OUTPUT_DIR / spec["filename"]
        poster.save(out_path, quality=96)
        generated.append(out_path)
    make_contact_sheet(generated)
    print(f"generated {len(generated)} posters in {OUTPUT_DIR}")


if __name__ == "__main__":
    main()
