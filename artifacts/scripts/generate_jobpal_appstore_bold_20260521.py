from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUT = ROOT / "artifacts/appstore_jobpal_20260521_bold"
ICON = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

W = 1320
H = 2868

POSTERS = [
    {
        "file": "01_track.png",
        "title": "投递进度\n一眼看清",
        "subtitle": "不用 Excel，也能管好所有申请",
        "shot": SCREENSHOT_DIR / "首页.jpg",
        "accent": "#2563EB",
        "accent2": "#15B8A6",
        "bg": "#F8FAFC",
        "angle": -3,
        "center": (746, 1978),
    },
    {
        "file": "02_find.png",
        "title": "岗位太多\n先看匹配的",
        "subtitle": "城市、学历、经验，筛掉不合适",
        "shot": SCREENSHOT_DIR / "发现职位.png",
        "accent": "#0EA5E9",
        "accent2": "#2563EB",
        "bg": "#F7FBFF",
        "angle": 3,
        "center": (590, 1978),
    },
    {
        "file": "03_ai_resume.png",
        "title": "AI 改简历\n直接按岗位来",
        "subtitle": "不是套模板，是围绕目标岗位优化",
        "shot": SCREENSHOT_DIR / "AI简历助手.png",
        "accent": "#7C3AED",
        "accent2": "#EC4899",
        "bg": "#FCFAFF",
        "angle": -3,
        "center": (748, 1978),
    },
    {
        "file": "04_detail.png",
        "title": "每个岗位\n都单独跟进",
        "subtitle": "进度、薪资、地点、面试记录放一起",
        "shot": SCREENSHOT_DIR / "职位详情.png",
        "accent": "#059669",
        "accent2": "#2563EB",
        "bg": "#F8FFFB",
        "angle": 3,
        "center": (590, 1978),
    },
    {
        "file": "05_calendar.png",
        "title": "面试安排\n不再撞车",
        "subtitle": "每一场面试，都放进时间线",
        "shot": SCREENSHOT_DIR / "面试日历.jpg",
        "accent": "#0284C7",
        "accent2": "#22C55E",
        "bg": "#F7FDFF",
        "angle": -2,
        "center": (740, 1978),
    },
    {
        "file": "06_data.png",
        "title": "哪里卡住\n数据告诉你",
        "subtitle": "投递、反馈、面试转化全部看清",
        "shot": SCREENSHOT_DIR / "求职分析.png",
        "accent": "#4F46E5",
        "accent2": "#F59E0B",
        "bg": "#FAFAFF",
        "angle": 3,
        "center": (590, 1978),
    },
]


def rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT), size=size, index=1 if bold else 0)


def cover(img: Image.Image, size: tuple[int, int], bias_y: float = 0.0) -> Image.Image:
    src_ratio = img.width / img.height
    target_ratio = size[0] / size[1]
    if src_ratio > target_ratio:
        new_h = size[1]
        new_w = round(new_h * src_ratio)
    else:
        new_w = size[0]
        new_h = round(new_w / src_ratio)
    resized = img.resize((new_w, new_h), Image.Resampling.LANCZOS)
    left = max(0, (new_w - size[0]) // 2)
    top = int(max(0, new_h - size[1]) * bias_y)
    return resized.crop((left, top, left + size[0], top + size[1]))


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size[0], size[1]), radius=radius, fill=255)
    return mask


def make_base(bg: str, accent: str, accent2: str) -> Image.Image:
    base = Image.new("RGBA", (W, H), (*rgb(bg), 255))
    d = ImageDraw.Draw(base)
    a = rgb(accent)
    b = rgb(accent2)

    # Crisp, non-circular graphic fields. No grid, no decorative bubbles.
    d.polygon([(0, 0), (W, 0), (W, 440), (0, 610)], fill=(255, 255, 255, 255))
    d.polygon([(0, 0), (520, 0), (320, 690), (0, 770)], fill=(*a, 20))
    d.polygon([(W, 0), (W, 925), (840, 720), (1045, 0)], fill=(*b, 28))
    d.polygon([(0, 2420), (W, 2140), (W, H), (0, H)], fill=(*a, 18))

    # Bottom stage for the large phone, still abstract but purposeful.
    d.rounded_rectangle((54, 660, W - 54, H + 180), radius=92, fill=(255, 255, 255, 210), outline=(226, 232, 240, 220), width=2)
    d.polygon([(54, 1060), (W - 54, 795), (W - 54, 995), (54, 1260)], fill=(*a, 18))
    d.polygon([(54, 1425), (W - 54, 1190), (W - 54, 1370), (54, 1605)], fill=(*b, 18))
    return base


def make_phone(path: Path, accent: str) -> Image.Image:
    phone_w = 1140
    phone_h = 2476
    pad = 34
    shell = Image.new("RGBA", (phone_w + pad * 2, phone_h + pad * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(shell)
    d.rounded_rectangle((0, 0, shell.width, shell.height), radius=126, fill=(11, 16, 26, 255))
    d.rounded_rectangle((14, 14, shell.width - 14, shell.height - 14), radius=112, fill=(255, 255, 255, 255))
    shot = Image.open(path).convert("RGBA")
    screen = cover(shot, (phone_w, phone_h), 0.0)
    screen.putalpha(rounded_mask((phone_w, phone_h), 94))
    shell.alpha_composite(screen, (pad, pad))
    island_w = 238
    island_h = 44
    ix = shell.width // 2 - island_w // 2
    iy = 58
    d.rounded_rectangle((ix, iy, ix + island_w, iy + island_h), radius=24, fill=(5, 7, 12, 238))
    d.ellipse((ix + island_w - 44, iy + 12, ix + island_w - 18, iy + 38), fill=(*rgb(accent), 230))
    return shell


def paste_rotated(base: Image.Image, layer: Image.Image, center: tuple[int, int], angle: float) -> None:
    rotated = layer.rotate(angle, expand=True, resample=Image.Resampling.BICUBIC)
    x = center[0] - rotated.width // 2
    y = center[1] - rotated.height // 2
    base.alpha_composite(rotated, (x, y))


def draw_phone(base: Image.Image, spec: dict) -> None:
    phone = make_phone(spec["shot"], spec["accent"])
    shadow = Image.new("RGBA", phone.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((26, 26, shadow.width - 26, shadow.height - 26), radius=120, fill=(15, 23, 42, 95))
    shadow = shadow.filter(ImageFilter.GaussianBlur(42))
    center = spec["center"]
    paste_rotated(base, shadow, (center[0] + 18, center[1] + 42), spec["angle"])
    paste_rotated(base, phone, center, spec["angle"])


def draw_header(base: Image.Image, spec: dict) -> None:
    d = ImageDraw.Draw(base)
    dark = (9, 14, 25)
    muted = (70, 83, 103)
    accent = rgb(spec["accent"])

    icon = Image.open(ICON).convert("RGBA").resize((72, 72), Image.Resampling.LANCZOS)
    base.alpha_composite(icon, (92, 74))
    d.text((184, 88), "JobPal", font=font(40, True), fill=dark)
    d.rounded_rectangle((92, 180, 250, 224), radius=22, fill=(*accent, 255))
    d.text((119, 187), "求职助手", font=font(23, True), fill=(255, 255, 255))

    y = 278
    for line in spec["title"].split("\n"):
        d.text((90, y), line, font=font(112, True), fill=dark)
        y += 126
    d.text((96, y + 24), spec["subtitle"], font=font(42), fill=muted)


def make_poster(spec: dict) -> Image.Image:
    base = make_base(spec["bg"], spec["accent"], spec["accent2"])
    draw_header(base, spec)
    draw_phone(base, spec)
    return base.convert("RGB")


def make_contact_sheet(paths: list[Path]) -> None:
    sheet = Image.new("RGB", (1600, 1160), (248, 250, 252))
    d = ImageDraw.Draw(sheet)
    d.text((48, 42), "JobPal App Store bold v2", font=font(50, True), fill=(15, 23, 42))
    d.text((48, 104), "无格子、无圆圈背景；大截图、少文字、功能直给。单图 1320 x 2868。", font=font(28), fill=(71, 85, 105))
    for i, path in enumerate(paths):
        img = Image.open(path).convert("RGB")
        thumb = cover(img, (214, 465), 0)
        x = 48 + (i % 6) * 255
        y = 180 + (i // 6) * 540
        sheet.paste(thumb, (x, y))
        d.rounded_rectangle((x - 2, y - 2, x + 216, y + 467), radius=12, outline=(203, 213, 225), width=2)
        d.text((x, y + 482), path.name, font=font(22), fill=(71, 85, 105))
    sheet.save(OUT / "preview_contact_sheet.jpg", quality=95)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    paths: list[Path] = []
    for spec in POSTERS:
        poster = make_poster(spec)
        path = OUT / spec["file"]
        poster.save(path, quality=96)
        paths.append(path)
    make_contact_sheet(paths)
    print(f"generated {len(paths)} posters in {OUT}")


if __name__ == "__main__":
    main()
