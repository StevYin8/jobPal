from __future__ import annotations

import math
from pathlib import Path
from typing import Iterable

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUTPUT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/claw-ops/xhs-post-02-posters/v6-functions")
ICON_PATH = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT_PATH = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

WIDTH = 1242
HEIGHT = 1660


POSTERS = [
    {
        "filename": "01-dashboard.png",
        "label": "首页总览",
        "title": "把所有投递进度\n放在一个首页里",
        "desc": "不是记在备忘录里，也不是散在聊天记录里。\n每一个岗位，当前走到哪一步，一眼就知道。",
        "chips": ["投递进度", "状态筛选", "最近面试"],
        "quote_title": "适合谁",
        "quote_lines": ["投了很多岗位，状态总是记不清", "想一眼看到哪些还在推进", "不想再靠手动翻聊天记录"],
        "footer": "首页把求职流程先盘清楚，再决定下一步。",
        "image": SCREENSHOT_DIR / "首页.jpg",
        "bg": ("#DCE9FF", "#BFD2FF"),
        "glow": "#7FA6FF",
    },
    {
        "filename": "02-discover.png",
        "label": "职位发现",
        "title": "先找值得投的岗位\n再决定要不要投",
        "desc": "职位信息、城市、经验、匹配标签放在同一个列表里。\n从“海投”切到“筛选后再投”。",
        "chips": ["岗位发现", "条件筛选", "匹配提示"],
        "quote_title": "这一页解决什么",
        "quote_lines": ["减少无效投递", "优先看更贴近目标的机会", "让投递动作更有选择"],
        "footer": "投得准，通常比投得多更重要。",
        "image": SCREENSHOT_DIR / "发现职位.png",
        "bg": ("#E6F6E9", "#C6E8CF"),
        "glow": "#8ED2A2",
    },
    {
        "filename": "03-job-detail.png",
        "label": "职位详情",
        "title": "每个岗位都能单独跟进\n不再只记一个公司名",
        "desc": "职位状态、薪资范围、地点、面试记录都落在同一个详情页里。\n真正把“一个岗位”管理完整。",
        "chips": ["详情页", "进度更新", "面试记录"],
        "quote_title": "你会得到",
        "quote_lines": ["岗位信息更完整", "进度变化有上下文", "后续复盘也更容易"],
        "footer": "记录越细，后面的判断就越稳。",
        "image": SCREENSHOT_DIR / "职位详情.png",
        "bg": ("#EAE5FF", "#D1C6FF"),
        "glow": "#A994FF",
    },
    {
        "filename": "04-calendar.png",
        "label": "面试日历",
        "title": "把面试放进日历里\n时间线会清楚很多",
        "desc": "哪天有面试、几点开始、线上还是线下，直接按日期查看。\n安排和提醒不再靠临时记忆。",
        "chips": ["日历视图", "面试提醒", "当天安排"],
        "quote_title": "常见价值",
        "quote_lines": ["避免时间撞车", "临近面试更容易进入状态", "把零散安排收进一条时间线"],
        "footer": "面试一旦多起来，时间管理就是核心能力。",
        "image": SCREENSHOT_DIR / "面试日历.jpg",
        "bg": ("#E4F0FF", "#C6DBFF"),
        "glow": "#83B2FF",
    },
    {
        "filename": "05-analysis.png",
        "label": "求职分析",
        "title": "别只记得自己很忙\n要看清楚卡点在哪",
        "desc": "投递、反馈、面试、完成率都放进同一条漏斗里。\n看到问题，才知道下一步该改什么。",
        "chips": ["数据复盘", "漏斗转化", "活跃度"],
        "quote_title": "为什么有用",
        "quote_lines": ["知道自己卡在投递还是反馈", "复盘不是凭感觉", "下一轮策略更好调整"],
        "footer": "数据不是压力，它是方向感。",
        "image": SCREENSHOT_DIR / "求职分析.png",
        "bg": ("#E2EBFF", "#C8D8FF"),
        "glow": "#91AFFF",
    },
    {
        "filename": "06-archive.png",
        "label": "历史档案",
        "title": "过去投过什么岗位\n以后也能随时翻出来",
        "desc": "历史岗位、录用结果、进行中状态集中留档。\n不是投完就算，而是把经验沉淀下来。",
        "chips": ["历史记录", "状态归档", "长期积累"],
        "quote_title": "长期价值",
        "quote_lines": ["回看曾经投过哪些方向", "保留不同公司阶段结果", "下一轮求职更容易复用经验"],
        "footer": "把经历留下来，下一次求职会轻很多。",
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


def draw_text_block(
    draw: ImageDraw.ImageDraw,
    position: tuple[int, int],
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, int, int],
    spacing: int = 10,
) -> int:
    x, y = position
    draw.multiline_text((x, y), text, font=font, fill=fill, spacing=spacing)
    bbox = draw.multiline_textbbox((x, y), text, font=font, spacing=spacing)
    return bbox[3]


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
    draw_glow(bg, (WIDTH - 150, 260), 240, spec["glow"], 135)
    draw_glow(bg, (240, HEIGHT - 240), 200, "#FFFFFF", 120)
    draw_glow(bg, (WIDTH // 2, HEIGHT // 2), 220, "#FFFFFF", 60)

    draw = ImageDraw.Draw(bg)
    dark = (14, 23, 42)
    body = (71, 85, 105)
    label_bg = (255, 255, 255, 210)
    card_fill = (255, 255, 255, 225)

    icon = Image.open(ICON_PATH).convert("RGBA").resize((48, 48), Image.Resampling.LANCZOS)
    bg.alpha_composite(icon, (72, 68))
    logo_font = load_font(28, bold=True)
    draw.text((132, 78), "JobPal", font=logo_font, fill=dark)

    label_font = load_font(30)
    title_font = load_font(78, bold=True)
    desc_font = load_font(30)
    chip_font = load_font(24)
    quote_title_font = load_font(28, bold=True)
    quote_font = load_font(28)
    footer_font = load_font(34)
    brand_font = load_font(22, bold=True)

    label_w = draw_chip(draw, 72, 148, spec["label"], label_bg, dark, label_font)
    _ = label_w

    title = wrap_text(spec["title"], title_font, 560)
    title_bottom = draw_text_block(draw, (72, 248), title, title_font, dark, spacing=4)
    desc = wrap_text(spec["desc"], desc_font, 520)
    desc_bottom = draw_text_block(draw, (72, title_bottom + 34), desc, desc_font, body, spacing=12)

    chip_y = desc_bottom + 36
    chip_x = 72
    for chip in spec["chips"]:
        chip_x += draw_chip(draw, chip_x, chip_y, chip, (255, 255, 255, 230), (65, 90, 119), chip_font) + 18

    screenshot = Image.open(spec["image"]).convert("RGBA")
    phone_size = (470, 1020)
    phone = fit_image(screenshot, phone_size)
    mask = round_mask(phone_size, 46)
    phone.putalpha(mask)

    phone_x = WIDTH - phone_size[0] - 72
    phone_y = 218
    add_shadow(bg, (phone_x - 8, phone_y + 18, phone_x + phone_size[0] + 8, phone_y + phone_size[1] + 18), radius=58, alpha=68)
    bg.alpha_composite(phone, (phone_x, phone_y))

    quote_x = 72
    quote_y = 980
    quote_w = 560
    quote_h = 300
    add_shadow(bg, (quote_x, quote_y + 8, quote_x + quote_w, quote_y + quote_h + 8), radius=38, alpha=45)
    draw.rounded_rectangle((quote_x, quote_y, quote_x + quote_w, quote_y + quote_h), radius=38, fill=card_fill)
    title_width = draw_chip(draw, quote_x + 28, quote_y + 26, spec["quote_title"], (255, 244, 229, 255), (123, 75, 35), quote_title_font)
    _ = title_width
    bullet_y = quote_y + 98
    for line in spec["quote_lines"]:
        draw.text((quote_x + 50, bullet_y), "•", font=quote_font, fill=body)
        wrapped = wrap_text(line, quote_font, quote_w - 110)
        bbox = draw.multiline_textbbox((quote_x + 92, bullet_y), wrapped, font=quote_font, spacing=8)
        draw.multiline_text((quote_x + 92, bullet_y), wrapped, font=quote_font, fill=body, spacing=8)
        bullet_y = bbox[3] + 18

    footer_x = 72
    footer_y = HEIGHT - 226
    footer_w = WIDTH - 144
    footer_h = 110
    draw.rounded_rectangle((footer_x, footer_y, footer_x + footer_w, footer_y + footer_h), radius=34, fill=(255, 255, 255, 235))
    draw.text((footer_x + 34, footer_y + 34), spec["footer"], font=footer_font, fill=dark)

    brand_y = HEIGHT - 92
    draw.rounded_rectangle((72, brand_y - 6, 186, brand_y + 46), radius=26, fill=(17, 24, 39))
    draw.text((96, brand_y + 6), "JobPal", font=brand_font, fill=(255, 255, 255))
    draw.text((216, brand_y + 6), "把求职流程管明白", font=load_font(24), fill=(71, 85, 105))

    return bg.convert("RGB")


def make_contact_sheet(images: Iterable[Path], output_path: Path) -> None:
    thumbs = [Image.open(path).convert("RGB") for path in images]
    sheet = Image.new("RGB", (1242, 1320), (247, 248, 252))
    draw = ImageDraw.Draw(sheet)
    draw.text((56, 42), "JobPal 功能宣传图预览 v6", font=load_font(52, bold=True), fill=(14, 23, 42))
    draw.text((56, 108), "主题：6 张真实功能页宣传图（已去掉 AI 简历页）", font=load_font(28), fill=(90, 99, 115))

    positions = [
        (48, 180), (431, 180), (814, 180),
        (48, 730), (431, 730), (814, 730),
    ]

    for img, (x, y), path in zip(thumbs, positions, images):
        thumb = img.resize((332, 444), Image.Resampling.LANCZOS)
        sheet.paste(thumb, (x, y))
        draw.text((x, y + 462), path.name, font=load_font(24), fill=(110, 118, 133))

    sheet.save(output_path, quality=95)


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    generated: list[Path] = []
    for spec in POSTERS:
        poster = make_poster(spec)
        out_path = OUTPUT_DIR / spec["filename"]
        poster.save(out_path, quality=95)
        generated.append(out_path)

    make_contact_sheet(generated, OUTPUT_DIR / "preview-all-6-v6.png")


if __name__ == "__main__":
    main()
