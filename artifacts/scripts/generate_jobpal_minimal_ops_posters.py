from __future__ import annotations

from pathlib import Path
from typing import Iterable

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUTPUT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/claw-ops/xhs-post-02-posters/v7-ops-minimal")
ICON_PATH = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT_PATH = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

WIDTH = 1242
HEIGHT = 1660


POSTERS = [
    {
        "filename": "01-home.png",
        "label": "首页总览",
        "title": "进度都在首页",
        "desc": "一眼看清每个岗位走到哪一步",
        "chips": ["投递进度", "状态筛选"],
        "footer": "不再靠记忆找状态",
        "image": SCREENSHOT_DIR / "首页.jpg",
        "bg": ("#DCE8FF", "#C6D6FF"),
        "glow": "#85A8FF",
    },
    {
        "filename": "02-discover.png",
        "label": "职位发现",
        "title": "先筛选，再投递",
        "desc": "少投错岗位，把时间留给更值得的机会",
        "chips": ["条件筛选", "匹配提示"],
        "footer": "投得准，比投得多重要",
        "image": SCREENSHOT_DIR / "发现职位.png",
        "bg": ("#E4F6E8", "#CDE7D4"),
        "glow": "#95D7A7",
    },
    {
        "filename": "03-calendar.png",
        "label": "面试日历",
        "title": "面试别再记错时间",
        "desc": "日期、时间、提醒，直接放进一条时间线",
        "chips": ["日历视图", "面试提醒"],
        "footer": "面试越多，越需要时间线",
        "image": SCREENSHOT_DIR / "面试日历.jpg",
        "bg": ("#E7F0FF", "#CEDCFF"),
        "glow": "#8CB3FF",
    },
    {
        "filename": "04-analysis.png",
        "label": "求职分析",
        "title": "用数据看卡点",
        "desc": "知道卡在投递、反馈，还是面试",
        "chips": ["漏斗复盘", "状态转化"],
        "footer": "有复盘，才有下一轮优化",
        "image": SCREENSHOT_DIR / "求职分析.png",
        "bg": ("#E5ECFF", "#D4DEFF"),
        "glow": "#96AEFF",
    },
    {
        "filename": "05-profile.png",
        "label": "职业档案",
        "title": "先把信息补完整",
        "desc": "求职方向越清楚，匹配结果越准确",
        "chips": ["职业档案", "能力标签"],
        "footer": "信息清楚，推荐才会更准",
        "image": SCREENSHOT_DIR / "职业档案.png",
        "bg": ("#F2ECFF", "#E2D8FF"),
        "glow": "#BAA2FF",
    },
    {
        "filename": "06-archive.png",
        "label": "历史档案",
        "title": "过去投过什么\n随时翻出来",
        "desc": "把记录留下来，下一轮还能继续用",
        "chips": ["历史记录", "状态归档"],
        "footer": "经验沉淀下来，下一次更轻松",
        "image": SCREENSHOT_DIR / "历史档案.png",
        "bg": ("#EEF0FF", "#DDDEFB"),
        "glow": "#B0B7ED",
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
            mix = min(1.0, max(0.0, (t * 0.82) + (x / max(1, w - 1)) * 0.18))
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


def add_shadow(
    base: Image.Image,
    rect: tuple[int, int, int, int],
    radius: int = 40,
    alpha: int = 55,
) -> None:
    overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    draw.rounded_rectangle(rect, radius=radius, fill=(15, 23, 42, alpha))
    overlay = overlay.filter(ImageFilter.GaussianBlur(28))
    base.alpha_composite(overlay)


def round_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle((0, 0, size[0], size[1]), radius=radius, fill=255)
    return mask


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
            test = current + char
            if current and font.getbbox(test)[2] > max_width:
                lines.append(current)
                current = char
            else:
                current = test
        lines.append(current)
    return "\n".join(lines)


def draw_chip(
    draw: ImageDraw.ImageDraw,
    x: int,
    y: int,
    text: str,
    font: ImageFont.FreeTypeFont,
) -> int:
    bbox = draw.textbbox((0, 0), text, font=font)
    width = bbox[2] - bbox[0] + 46
    height = bbox[3] - bbox[1] + 28
    draw.rounded_rectangle((x, y, x + width, y + height), radius=height // 2, fill=(255, 255, 255, 210))
    draw.text((x + 23, y + 12), text, font=font, fill=(73, 92, 120))
    return width


def make_poster(spec: dict, index: int) -> Image.Image:
    bg = make_gradient((WIDTH, HEIGHT), spec["bg"][0], spec["bg"][1]).convert("RGBA")
    draw_glow(bg, (WIDTH - 180, 280), 280, spec["glow"], 120)
    draw_glow(bg, (WIDTH // 2, HEIGHT - 260), 260, "#FFFFFF", 85)

    dark = (15, 23, 42)
    body = (82, 97, 120)
    draw = ImageDraw.Draw(bg)

    icon = Image.open(ICON_PATH).convert("RGBA").resize((42, 42), Image.Resampling.LANCZOS)
    bg.alpha_composite(icon, (74, 66))
    draw.text((128, 74), "JobPal", font=load_font(26, bold=True), fill=dark)
    draw.text((WIDTH - 152, 74), f"{index:02d}", font=load_font(34, bold=True), fill=(255, 255, 255, 150))

    label_font = load_font(30)
    title_font = load_font(90, bold=True)
    desc_font = load_font(32)
    chip_font = load_font(24)
    footer_font = load_font(36, bold=True)

    label_text = spec["label"]
    label_bbox = draw.textbbox((0, 0), label_text, font=label_font)
    label_w = label_bbox[2] - label_bbox[0] + 54
    label_h = label_bbox[3] - label_bbox[1] + 28
    draw.rounded_rectangle((72, 140, 72 + label_w, 140 + label_h), radius=label_h // 2, fill=(255, 255, 255, 225))
    draw.text((98, 154), label_text, font=label_font, fill=dark)

    title = wrap_text(spec["title"], title_font, 720)
    draw.multiline_text((72, 250), title, font=title_font, fill=dark, spacing=6)
    title_bbox = draw.multiline_textbbox((72, 250), title, font=title_font, spacing=6)

    desc = wrap_text(spec["desc"], desc_font, 700)
    draw.multiline_text((72, title_bbox[3] + 32), desc, font=desc_font, fill=body, spacing=10)
    desc_bbox = draw.multiline_textbbox((72, title_bbox[3] + 32), desc, font=desc_font, spacing=10)

    chip_x = 72
    chip_y = desc_bbox[3] + 34
    for chip in spec["chips"]:
        chip_x += draw_chip(draw, chip_x, chip_y, chip, chip_font) + 14

    phone_size = (560, 980)
    screenshot = Image.open(spec["image"]).convert("RGBA")
    phone = fit_image(screenshot, phone_size)
    phone.putalpha(round_mask(phone_size, 52))
    phone_x = (WIDTH - phone_size[0]) // 2
    phone_y = 560
    add_shadow(bg, (phone_x - 8, phone_y + 18, phone_x + phone_size[0] + 8, phone_y + phone_size[1] + 18), radius=58, alpha=70)
    bg.alpha_composite(phone, (phone_x, phone_y))

    footer_x = 72
    footer_y = 1490
    footer_w = WIDTH - 144
    footer_h = 102
    draw.rounded_rectangle((footer_x, footer_y, footer_x + footer_w, footer_y + footer_h), radius=32, fill=(255, 255, 255, 228))
    draw.text((footer_x + 34, footer_y + 28), spec["footer"], font=footer_font, fill=dark)

    return bg.convert("RGB")


def make_contact_sheet(images: Iterable[Path], output_path: Path) -> None:
    thumbs = [Image.open(path).convert("RGB") for path in images]
    sheet = Image.new("RGB", (1242, 1320), (247, 248, 252))
    draw = ImageDraw.Draw(sheet)
    draw.text((56, 42), "JobPal 运营极简版预览 v7", font=load_font(52, bold=True), fill=(15, 23, 42))
    draw.text((56, 108), "策略：少文字、强标题、大截图、单页单卖点", font=load_font(28), fill=(90, 99, 115))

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
    for idx, spec in enumerate(POSTERS, start=1):
        poster = make_poster(spec, idx)
        out_path = OUTPUT_DIR / spec["filename"]
        poster.save(out_path, quality=95)
        generated.append(out_path)

    make_contact_sheet(generated, OUTPUT_DIR / "preview-all-6-v7.png")


if __name__ == "__main__":
    main()
