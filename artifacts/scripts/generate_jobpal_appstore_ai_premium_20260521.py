from __future__ import annotations

import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUT = ROOT / "artifacts/appstore_jobpal_20260521_ai_premium"
ICON = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

W = 1320
H = 2868

POSTERS = [
    {
        "file": "01_ai_home.png",
        "eyebrow": "JOBPAL AI",
        "title": "求职进度\n终于清楚了",
        "subtitle": "把投递、面试、录用状态收进一个 AI 工作台",
        "shot": SCREENSHOT_DIR / "首页.jpg",
        "crop": (0.00, 0.00, 1.00, 1.00),
        "accent": "#1877FF",
        "accent2": "#7C3AED",
        "glow": "#22D3EE",
        "phone": (780, 2020, -4),
        "glass": "所有申请，一眼看见",
    },
    {
        "file": "02_match.png",
        "eyebrow": "SMART MATCH",
        "title": "先看\n更值得投的岗位",
        "subtitle": "城市、学历、经验与匹配度，帮你更快筛掉噪音",
        "shot": SCREENSHOT_DIR / "发现职位.png",
        "crop": (0.00, 0.00, 1.00, 1.00),
        "accent": "#0EA5E9",
        "accent2": "#2563EB",
        "glow": "#7C3AED",
        "phone": (545, 2020, 4),
        "glass": "匹配优先，少投错",
    },
    {
        "file": "03_resume_ai.png",
        "eyebrow": "AI RESUME",
        "title": "简历优化\n直接按岗位来",
        "subtitle": "不是模板填空，而是围绕目标岗位重写表达",
        "shot": SCREENSHOT_DIR / "AI简历助手.png",
        "crop": (0.00, 0.00, 1.00, 1.00),
        "accent": "#7C3AED",
        "accent2": "#EC4899",
        "glow": "#22D3EE",
        "phone": (780, 2020, -4),
        "glass": "AI 生成可投递版本",
    },
    {
        "file": "04_job_detail.png",
        "eyebrow": "TRACK EACH ROLE",
        "title": "每个岗位\n都有独立档案",
        "subtitle": "进度、薪资、地点、面试记录，不再散在聊天里",
        "shot": SCREENSHOT_DIR / "职位详情.png",
        "crop": (0.00, 0.00, 1.00, 1.00),
        "accent": "#13B981",
        "accent2": "#1877FF",
        "glow": "#22D3EE",
        "phone": (545, 2020, 4),
        "glass": "跟进到最后一步",
    },
    {
        "file": "05_interview.png",
        "eyebrow": "INTERVIEW TIMELINE",
        "title": "面试安排\n不会撞车",
        "subtitle": "日历、提醒、面试时间线，重要节点提前看见",
        "shot": SCREENSHOT_DIR / "面试日历.jpg",
        "crop": (0.00, 0.00, 1.00, 1.00),
        "accent": "#1877FF",
        "accent2": "#22C55E",
        "glow": "#22D3EE",
        "phone": (780, 2020, -3),
        "glass": "下一场面试更从容",
    },
    {
        "file": "06_insights.png",
        "eyebrow": "CAREER INSIGHTS",
        "title": "哪里卡住\n数据会告诉你",
        "subtitle": "从投递到面试，把求职转化看成一条清晰路径",
        "shot": SCREENSHOT_DIR / "求职分析.png",
        "crop": (0.00, 0.00, 1.00, 1.00),
        "accent": "#6366F1",
        "accent2": "#1877FF",
        "glow": "#F59E0B",
        "phone": (545, 2020, 4),
        "glass": "复盘不是凭感觉",
    },
]


def rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT), size=size, index=1 if bold else 0)


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size[0], size[1]), radius=radius, fill=255)
    return mask


def crop_source(img: Image.Image, box: tuple[float, float, float, float]) -> Image.Image:
    x1, y1, x2, y2 = box
    return img.crop((round(img.width * x1), round(img.height * y1), round(img.width * x2), round(img.height * y2)))


def cover(img: Image.Image, size: tuple[int, int]) -> Image.Image:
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
    top = max(0, (new_h - size[1]) // 2)
    return resized.crop((left, top, left + size[0], top + size[1]))


def contain_on_blur(img: Image.Image, size: tuple[int, int]) -> Image.Image:
    src_ratio = img.width / img.height
    dst_ratio = size[0] / size[1]
    if src_ratio > dst_ratio:
        new_w = size[0]
        new_h = round(new_w / src_ratio)
    else:
        new_h = size[1]
        new_w = round(new_h * src_ratio)

    bg = cover(img, size).filter(ImageFilter.GaussianBlur(24))
    bg = Image.blend(bg, Image.new("RGBA", size, (255, 255, 255, 255)), 0.24)
    foreground = img.resize((new_w, new_h), Image.Resampling.LANCZOS)
    bg.alpha_composite(foreground, ((size[0] - new_w) // 2, (size[1] - new_h) // 2))
    return bg


def mesh_background(accent: str, accent2: str, glow: str) -> Image.Image:
    base = Image.new("RGBA", (W, H), (250, 248, 243, 255))
    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    colors = [
        (*rgb(accent), 62),
        (*rgb(accent2), 52),
        (*rgb(glow), 46),
        (255, 255, 255, 170),
        (250, 236, 255, 86),
    ]
    blobs = [
        (-360, 360, 700, 1460, colors[0]),
        (730, 120, 1640, 1050, colors[1]),
        (160, 1380, 1260, 2550, colors[2]),
        (610, 1750, 1620, 3040, colors[0]),
        (-200, -220, 700, 520, colors[3]),
        (390, 530, 1170, 1340, colors[4]),
    ]
    for box in blobs:
        d.ellipse(box[:4], fill=box[4])
    overlay = overlay.filter(ImageFilter.GaussianBlur(120))
    base.alpha_composite(overlay)

    # Subtle warm vignette and paper-like noise, so the background feels cinematic, not flat.
    vignette = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    vd = ImageDraw.Draw(vignette)
    vd.rectangle((0, 0, W, H), fill=(255, 250, 242, 40))
    base.alpha_composite(vignette)
    random.seed(21)
    noise = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    np = noise.load()
    for y in range(0, H, 2):
        for x in range(0, W, 2):
            value = random.randint(0, 9)
            if value:
                np[x, y] = (255, 255, 255, value)
    base.alpha_composite(noise)
    return base


def make_phone_crop(path: Path, crop: tuple[float, float, float, float], accent: str) -> Image.Image:
    # iPhone 17 Pro Max display resolution is 1320 x 2868, so keep the
    # mockup at the same 2.17:1 height-to-width ratio. Close-up comes from
    # canvas cropping and scale, not from distorting the device.
    phone_w = 930
    phone_h = round(phone_w * 2868 / 1320)
    pad = 34
    phone = Image.new("RGBA", (phone_w + pad * 2, phone_h + pad * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(phone)
    d.rounded_rectangle((0, 0, phone.width, phone.height), radius=108, fill=(8, 13, 24, 255))
    d.rounded_rectangle((14, 14, phone.width - 14, phone.height - 14), radius=94, fill=(255, 255, 255, 255))

    source = crop_source(Image.open(path).convert("RGBA"), crop)
    screen = cover(source, (phone_w, phone_h))
    screen.putalpha(rounded_mask((phone_w, phone_h), 78))
    phone.alpha_composite(screen, (pad, pad))

    island_w = 214
    island_h = 42
    ix = phone.width // 2 - island_w // 2
    iy = 56
    d.rounded_rectangle((ix, iy, ix + island_w, iy + island_h), radius=22, fill=(3, 6, 12, 235))
    d.ellipse((ix + island_w - 42, iy + 12, ix + island_w - 18, iy + 36), fill=(*rgb(accent), 230))
    return phone


def paste_rotated(base: Image.Image, layer: Image.Image, center: tuple[int, int], angle: float) -> None:
    rotated = layer.rotate(angle, expand=True, resample=Image.Resampling.BICUBIC)
    base.alpha_composite(rotated, (center[0] - rotated.width // 2, center[1] - rotated.height // 2))


def draw_frosted_card(base: Image.Image, text: str, accent: str, x: int, y: int) -> None:
    # Blur the underlying region, then add translucent glass and soft border.
    w, h = 520, 142
    region = base.crop((x, y, x + w, y + h)).filter(ImageFilter.GaussianBlur(18))
    base.paste(region, (x, y))
    glass = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    d = ImageDraw.Draw(glass)
    d.rounded_rectangle((0, 0, w, h), radius=42, fill=(255, 255, 255, 178), outline=(255, 255, 255, 210), width=2)
    d.ellipse((34, 42, 82, 90), fill=(*rgb(accent), 235))
    d.text((112, 42), text, font=font(34, True), fill=(15, 23, 42))
    shadow = Image.new("RGBA", (w + 80, h + 80), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((40, 40, w + 40, h + 40), radius=42, fill=(15, 23, 42, 34))
    shadow = shadow.filter(ImageFilter.GaussianBlur(24))
    base.alpha_composite(shadow, (x - 40, y - 36))
    base.alpha_composite(glass, (x, y))


def draw_header(base: Image.Image, spec: dict) -> None:
    d = ImageDraw.Draw(base)
    dark = (7, 12, 23)
    muted = (76, 89, 109)
    accent = rgb(spec["accent"])

    icon = Image.open(ICON).convert("RGBA").resize((68, 68), Image.Resampling.LANCZOS)
    base.alpha_composite(icon, (86, 78))
    d.text((174, 92), "JobPal", font=font(40, True), fill=dark)
    d.text((88, 188), spec["eyebrow"], font=font(24, True), fill=(*accent, 230))

    y = 256
    for line in spec["title"].split("\n"):
        d.text((84, y), line, font=font(112, True), fill=dark)
        y += 126
    d.text((90, y + 26), spec["subtitle"], font=font(39), fill=muted)


def draw_editorial_arcs(base: Image.Image, accent: str, accent2: str) -> None:
    # Hairline curves add editorial depth without becoming hard decoration.
    d = ImageDraw.Draw(base)
    for i, alpha in enumerate((18, 12, 8)):
        inset = 120 + i * 82
        d.arc((inset, 760 + i * 80, W + 480 - inset, 2500 + i * 80), 188, 322, fill=(*rgb(accent), alpha), width=2)
        d.arc((-460 + inset, 980 + i * 90, W - inset, 2800 + i * 90), 218, 350, fill=(*rgb(accent2), alpha), width=2)


def draw_phone(base: Image.Image, spec: dict) -> None:
    phone = make_phone_crop(spec["shot"], spec["crop"], spec["accent"])
    center_x, center_y, angle = spec["phone"]
    shadow = Image.new("RGBA", phone.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((24, 24, shadow.width - 24, shadow.height - 24), radius=108, fill=(15, 23, 42, 88))
    shadow = shadow.filter(ImageFilter.GaussianBlur(42))
    paste_rotated(base, shadow, (center_x + 18, center_y + 44), angle)
    paste_rotated(base, phone, (center_x, center_y), angle)


def make_poster(spec: dict) -> Image.Image:
    base = mesh_background(spec["accent"], spec["accent2"], spec["glow"])
    draw_editorial_arcs(base, spec["accent"], spec["accent2"])
    draw_header(base, spec)
    draw_phone(base, spec)
    card_x = 92 if spec["phone"][2] > 0 else 710
    draw_frosted_card(base, spec["glass"], spec["accent"], card_x, 2240)
    return base.convert("RGB")


def make_contact_sheet(paths: list[Path]) -> None:
    sheet = Image.new("RGB", (1600, 1160), (248, 250, 252))
    d = ImageDraw.Draw(sheet)
    d.text((48, 42), "JobPal AI premium App Store", font=font(50, True), fill=(15, 23, 42))
    d.text((48, 104), "Apple Intelligence / Linear / Perplexity inspired. Mesh glow, close-up crops, floating iPhone.", font=font(25), fill=(71, 85, 105))
    for i, path in enumerate(paths):
        img = Image.open(path).convert("RGB")
        thumb = cover(img, (214, 465))
        x = 48 + i * 255
        y = 180
        sheet.paste(thumb, (x, y))
        d.rounded_rectangle((x - 2, y - 2, x + 216, y + 467), radius=12, outline=(203, 213, 225), width=2)
        d.text((x, y + 482), path.name, font=font(22), fill=(71, 85, 105))
    sheet.save(OUT / "preview_contact_sheet.jpg", quality=95)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    paths: list[Path] = []
    for spec in POSTERS:
        img = make_poster(spec)
        out = OUT / spec["file"]
        img.save(out, quality=96)
        paths.append(out)
    make_contact_sheet(paths)
    print(f"generated {len(paths)} posters in {OUT}")


if __name__ == "__main__":
    main()
