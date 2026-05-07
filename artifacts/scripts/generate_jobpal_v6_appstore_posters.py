from __future__ import annotations

from pathlib import Path
from typing import Iterable

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUTPUT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/claw-ops/xhs-post-02-posters/v6.2-appstore-1242x2688")
ICON_PATH = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT_PATH = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

WIDTH = 1242
HEIGHT = 2688


POSTERS = [
    {
        "filename": "01-dashboard.png",
        "label": "首页总览",
        "title": "所有投递进度\n都在一个首页里",
        "desc": "每个岗位走到哪一步，一眼就知道",
        "chips": ["投递进度", "状态筛选"],
        "quote_title": "适合谁",
        "quote_lines": ["投得多，状态总记不清", "想先看清哪些还在推进"],
        "footer": "先把流程盘清楚，再决定下一步。",
        "image": SCREENSHOT_DIR / "首页.jpg",
        "bg": ("#DCE9FF", "#BFD2FF"),
        "glow": "#7FA6FF",
    },
    {
        "filename": "02-discover.png",
        "label": "职位发现",
        "title": "先找值得投的岗位\n再决定要不要投",
        "desc": "少投错岗位，把时间留给更合适的机会",
        "chips": ["条件筛选", "匹配提示"],
        "quote_title": "这一页解决什么",
        "quote_lines": ["减少无效投递", "优先看更贴近目标的机会"],
        "footer": "投得准，比投得多更重要。",
        "image": SCREENSHOT_DIR / "发现职位.png",
        "bg": ("#E6F6E9", "#C6E8CF"),
        "glow": "#8ED2A2",
    },
    {
        "filename": "03-job-detail.png",
        "label": "职位详情",
        "title": "每个岗位都能单独跟进\n不再只记公司名",
        "desc": "状态、地点、面试记录，都放在同一个详情页",
        "chips": ["进度更新", "面试记录"],
        "quote_title": "你会得到",
        "quote_lines": ["岗位信息更完整", "后续复盘也更轻松"],
        "footer": "记录越清楚，判断就越稳。",
        "image": SCREENSHOT_DIR / "职位详情.png",
        "bg": ("#EAE5FF", "#D1C6FF"),
        "glow": "#A994FF",
    },
    {
        "filename": "04-calendar.png",
        "label": "面试日历",
        "title": "把面试放进日历里\n时间线会清楚很多",
        "desc": "哪天有面试、几点开始，直接按日期查看",
        "chips": ["日历视图", "面试提醒"],
        "quote_title": "常见价值",
        "quote_lines": ["避免时间撞车", "把安排收进一条时间线"],
        "footer": "面试一多，时间管理就很关键。",
        "image": SCREENSHOT_DIR / "面试日历.jpg",
        "bg": ("#E4F0FF", "#C6DBFF"),
        "glow": "#83B2FF",
    },
    {
        "filename": "05-analysis.png",
        "label": "求职分析",
        "title": "别只记得自己很忙\n要看清卡点在哪",
        "desc": "知道自己卡在投递、反馈，还是面试",
        "chips": ["数据复盘", "漏斗转化"],
        "quote_title": "为什么有用",
        "quote_lines": ["复盘不是凭感觉", "下一轮更容易调整"],
        "footer": "数据不是压力，它是方向感。",
        "image": SCREENSHOT_DIR / "求职分析.png",
        "bg": ("#E2EBFF", "#C8D8FF"),
        "glow": "#91AFFF",
    },
    {
        "filename": "06-archive.png",
        "label": "历史档案",
        "title": "过去投过什么岗位\n以后也能随时翻出来",
        "desc": "把记录留下来，下一轮求职还能继续用",
        "chips": ["历史记录", "状态归档"],
        "quote_title": "长期价值",
        "quote_lines": ["回看投过哪些方向", "保留不同阶段结果"],
        "footer": "把经验沉淀下来，下一次会轻很多。",
        "image": SCREENSHOT_DIR / "历史档案.png",
        "bg": ("#EEF0FF", "#D9DDFD"),
        "glow": "#A4AFE8",
    },
]


def hex_to_rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    index = 1 if bold else 0
    return ImageFont.truetype(str(FONT_PATH), size=size, index=index)


def make_gradient(size: tuple[int, int], c1: str, c2: str) -> Image.Image:
    w, h = size
    start = hex_to_rgb(c1)
    end = hex_to_rgb(c2)
    img = Image.new("RGB", size)
    px = img.load()
    for y in range(h):
        t = y / max(1, h - 1)
        for x in range(w):
            mix = min(1.0, max(0.0, (t * 0.78) + (x / max(1, w - 1)) * 0.22))
            px[x, y] = tuple(
                int(start[i] * (1.0 - mix) + end[i] * mix) for i in range(3)
            )
    return img


def draw_glow(base: Image.Image, center: tuple[int, int], radius: int, color: str, alpha: int) -> None:
    overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    rgb = hex_to_rgb(color)
    x, y = center
    draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=(*rgb, alpha))
    overlay = overlay.filter(ImageFilter.GaussianBlur(radius // 2))
    base.alpha_composite(overlay)


def round_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle((0, 0, size[0], size[1]), radius=radius, fill=255)
    return mask


def add_shadow(base: Image.Image, rect: tuple[int, int, int, int], radius: int = 40, alpha: int = 50) -> None:
    overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    x1, y1, x2, y2 = rect
    draw.rounded_rectangle((x1, y1, x2, y2), radius=radius, fill=(15, 23, 42, alpha))
    overlay = overlay.filter(ImageFilter.GaussianBlur(28))
    base.alpha_composite(overlay)


def fit_image(img: Image.Image, target_size: tuple[int, int]) -> Image.Image:
    source_ratio = img.width / img.height
    target_ratio = target_size[0] / target_size[1]
    if source_ratio > target_ratio:
        new_height = target_size[1]
        new_width = int(new_height * source_ratio)
    else:
        new_width = target_size[0]
        new_height = int(new_width / source_ratio)

    resized = img.resize((new_width, new_height), Image.Resampling.LANCZOS)
    left = max(0, (new_width - target_size[0]) // 2)
    top = max(0, (new_height - target_size[1]) // 2)
    return resized.crop((left, top, left + target_size[0], top + target_size[1]))


def wrap_text(text: str, font: ImageFont.FreeTypeFont, max_width: int) -> str:
    lines: list[str] = []
    for paragraph in text.split("\n"):
        current = ""
        for char in paragraph:
            trial = current + char
            width = font.getbbox(trial)[2]
            if current and width > max_width:
                lines.append(current)
                current = char
            else:
                current = trial
        lines.append(current)
    return "\n".join(lines)


def draw_chip(
    draw: ImageDraw.ImageDraw,
    x: int,
    y: int,
    text: str,
    bg_color: tuple[int, int, int, int],
    text_color: tuple[int, int, int],
    font: ImageFont.FreeTypeFont,
) -> int:
    bbox = draw.textbbox((0, 0), text, font=font)
    pad_x = 24
    pad_y = 14
    width = bbox[2] - bbox[0] + pad_x * 2
    height = bbox[3] - bbox[1] + pad_y * 2
    draw.rounded_rectangle((x, y, x + width, y + height), radius=height // 2, fill=bg_color)
    draw.text((x + pad_x, y + pad_y - 2), text, font=font, fill=text_color)
    return width


def make_poster(spec: dict) -> Image.Image:
    bg = make_gradient((WIDTH, HEIGHT), spec["bg"][0], spec["bg"][1]).convert("RGBA")
    draw_glow(bg, (WIDTH - 120, 300), 260, spec["glow"], 130)
    draw_glow(bg, (250, HEIGHT - 280), 230, "#FFFFFF", 110)
    draw_glow(bg, (WIDTH // 2, HEIGHT // 2), 260, "#FFFFFF", 55)

    draw = ImageDraw.Draw(bg)
    dark = (14, 23, 42)
    body = (71, 85, 105)
    label_bg = (255, 255, 255, 210)
    card_fill = (255, 255, 255, 225)

    icon = Image.open(ICON_PATH).convert("RGBA").resize((52, 52), Image.Resampling.LANCZOS)
    bg.alpha_composite(icon, (74, 72))
    draw.text((140, 80), "JobPal", font=load_font(30, bold=True), fill=dark)

    label_font = load_font(34)
    title_font = load_font(82, bold=True)
    desc_font = load_font(34)
    chip_font = load_font(26)
    quote_title_font = load_font(30, bold=True)
    quote_font = load_font(30)
    footer_font = load_font(46)
    brand_font = load_font(24, bold=True)
    brand_sub_font = load_font(26)

    draw_chip(draw, 74, 172, spec["label"], label_bg, dark, label_font)

    title = wrap_text(spec["title"], title_font, 570)
    draw.multiline_text((74, 292), title, font=title_font, fill=dark, spacing=8)
    title_bbox = draw.multiline_textbbox((74, 292), title, font=title_font, spacing=8)

    desc = wrap_text(spec["desc"], desc_font, 540)
    draw.multiline_text((74, title_bbox[3] + 34), desc, font=desc_font, fill=body, spacing=12)
    desc_bbox = draw.multiline_textbbox((74, title_bbox[3] + 34), desc, font=desc_font, spacing=12)

    chip_y = desc_bbox[3] + 40
    chip_x = 74
    for chip in spec["chips"]:
        chip_x += draw_chip(draw, chip_x, chip_y, chip, (255, 255, 255, 232), (65, 90, 119), chip_font) + 18

    screenshot = Image.open(spec["image"]).convert("RGBA")
    phone_size = (560, 1210)
    phone = fit_image(screenshot, phone_size)
    phone.putalpha(round_mask(phone_size, 48))

    phone_x = WIDTH - phone_size[0] - 72
    phone_y = 390
    add_shadow(bg, (phone_x - 8, phone_y + 18, phone_x + phone_size[0] + 8, phone_y + phone_size[1] + 18), radius=60, alpha=72)
    bg.alpha_composite(phone, (phone_x, phone_y))

    quote_x = 74
    quote_y = 1730
    quote_w = 600
    quote_h = 290
    add_shadow(bg, (quote_x, quote_y + 8, quote_x + quote_w, quote_y + quote_h + 8), radius=40, alpha=42)
    draw.rounded_rectangle((quote_x, quote_y, quote_x + quote_w, quote_y + quote_h), radius=40, fill=card_fill)
    draw_chip(draw, quote_x + 30, quote_y + 26, spec["quote_title"], (255, 244, 229, 255), (123, 75, 35), quote_title_font)

    bullet_y = quote_y + 100
    for line in spec["quote_lines"]:
        draw.text((quote_x + 54, bullet_y), "•", font=quote_font, fill=body)
        wrapped = wrap_text(line, quote_font, quote_w - 118)
        draw.multiline_text((quote_x + 98, bullet_y), wrapped, font=quote_font, fill=body, spacing=8)
        bbox = draw.multiline_textbbox((quote_x + 98, bullet_y), wrapped, font=quote_font, spacing=8)
        bullet_y = bbox[3] + 18

    footer_x = 56
    footer_y = 2195
    footer_w = WIDTH - 112
    footer_h = 330
    add_shadow(bg, (footer_x, footer_y + 12, footer_x + footer_w, footer_y + footer_h + 12), radius=44, alpha=36)
    draw.rounded_rectangle((footer_x, footer_y, footer_x + footer_w, footer_y + footer_h), radius=44, fill=(255, 255, 255, 236))
    draw.text((footer_x + 44, footer_y + 52), spec["footer"], font=footer_font, fill=dark)
    draw.rounded_rectangle((footer_x + 44, footer_y + 206, footer_x + 164, footer_y + 262), radius=28, fill=(17, 24, 39))
    draw.text((footer_x + 70, footer_y + 220), "JobPal", font=brand_font, fill=(255, 255, 255))
    draw.text((footer_x + 194, footer_y + 220), "把求职流程管明白", font=brand_sub_font, fill=(71, 85, 105))

    return bg.convert("RGB")


def make_contact_sheet(images: Iterable[Path], output_path: Path) -> None:
    thumbs = [Image.open(path).convert("RGB") for path in images]
    sheet = Image.new("RGB", (1242, 1320), (247, 248, 252))
    draw = ImageDraw.Draw(sheet)
    draw.text((56, 42), "JobPal App Store 尺寸预览 v6.2", font=load_font(50, bold=True), fill=(14, 23, 42))
    draw.text((56, 108), "尺寸：1242 × 2688，保留原版风格并重排长图布局", font=load_font(28), fill=(90, 99, 115))

    positions = [
        (48, 180), (431, 180), (814, 180),
        (48, 730), (431, 730), (814, 730),
    ]
    for img, (x, y), path in zip(thumbs, positions, images):
        thumb = fit_image(img, (332, 718))
        sheet.paste(thumb, (x, y))
        draw.text((x, y + 734), path.name, font=load_font(22), fill=(110, 118, 133))

    sheet.save(output_path, quality=95)


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    generated: list[Path] = []
    for spec in POSTERS:
        poster = make_poster(spec)
        out_path = OUTPUT_DIR / spec["filename"]
        poster.save(out_path, quality=95)
        generated.append(out_path)

    make_contact_sheet(generated, OUTPUT_DIR / "preview-all-6-v6.2.png")


if __name__ == "__main__":
    main()
