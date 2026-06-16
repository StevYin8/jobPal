from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUT = ROOT / "artifacts/appstore_jobpal_20260520_clean"
ICON = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

W = 1320
H = 2868


POSTERS = [
    {
        "file": "01_track.png",
        "title": "投递进度\n一眼看清",
        "subtitle": "告别表格，所有岗位状态集中管理",
        "shot": SCREENSHOT_DIR / "首页.jpg",
        "accent": "#2563EB",
        "bg": ("#F8FBFF", "#E4F0FF"),
        "crop": 0.0,
        "angle": -3,
    },
    {
        "file": "02_find.png",
        "title": "找到\n更匹配的岗位",
        "subtitle": "按城市、学历、经验快速筛选机会",
        "shot": SCREENSHOT_DIR / "发现职位.png",
        "accent": "#0EA5E9",
        "bg": ("#F7FCFF", "#E1F5FF"),
        "crop": 0.0,
        "angle": 3,
    },
    {
        "file": "03_ai_resume.png",
        "title": "AI 帮你\n改简历",
        "subtitle": "结合目标岗位，生成更能投的简历",
        "shot": SCREENSHOT_DIR / "AI简历助手.png",
        "accent": "#8B5CF6",
        "bg": ("#FCFAFF", "#F0E7FF"),
        "crop": 0.0,
        "angle": -3,
    },
    {
        "file": "04_detail.png",
        "title": "每个岗位\n单独跟进",
        "subtitle": "进度、薪资、地点、面试记录不再散落",
        "shot": SCREENSHOT_DIR / "职位详情.png",
        "accent": "#10B981",
        "bg": ("#FBFFFC", "#E5F8EF"),
        "crop": 0.0,
        "angle": 3,
    },
    {
        "file": "05_calendar.png",
        "title": "面试安排\n不再撞车",
        "subtitle": "用日历管理每一次面试和提醒",
        "shot": SCREENSHOT_DIR / "面试日历.jpg",
        "accent": "#0284C7",
        "bg": ("#F7FDFF", "#DFF6FF"),
        "crop": 0.0,
        "angle": -2,
    },
    {
        "file": "06_data.png",
        "title": "哪里卡住\n数据告诉你",
        "subtitle": "复盘投递、反馈、面试到录用的转化",
        "shot": SCREENSHOT_DIR / "求职分析.png",
        "accent": "#6366F1",
        "bg": ("#FAFAFF", "#E9EAFF"),
        "crop": 0.0,
        "angle": 3,
    },
]


def rgb(hex_color: str) -> tuple[int, int, int]:
    value = hex_color.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT), size=size, index=1 if bold else 0)


def gradient(top: str, bottom: str) -> Image.Image:
    c1 = rgb(top)
    c2 = rgb(bottom)
    image = Image.new("RGB", (W, H))
    px = image.load()
    for y in range(H):
        t = y / (H - 1)
        for x in range(W):
            side_light = (1 - abs((x / W) - 0.5) * 2) * 0.08
            mix = max(0, min(1, t * 0.9 - side_light))
            px[x, y] = tuple(round(c1[i] * (1 - mix) + c2[i] * mix) for i in range(3))
    return image.convert("RGBA")


def cover(image: Image.Image, size: tuple[int, int], y_bias: float = 0.0) -> Image.Image:
    wr = image.width / image.height
    tr = size[0] / size[1]
    if wr > tr:
        nh = size[1]
        nw = round(nh * wr)
    else:
        nw = size[0]
        nh = round(nw / wr)
    resized = image.resize((nw, nh), Image.Resampling.LANCZOS)
    left = max(0, (nw - size[0]) // 2)
    extra_y = max(0, nh - size[1])
    top = int(extra_y * y_bias)
    return resized.crop((left, top, left + size[0], top + size[1]))


def mask_round(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle((0, 0, size[0], size[1]), radius=radius, fill=255)
    return mask


def phone_frame(path: Path, accent: str, y_bias: float) -> Image.Image:
    phone_w = 1048
    phone_h = 2276
    pad = 34
    shell = Image.new("RGBA", (phone_w + pad * 2, phone_h + pad * 2), (0, 0, 0, 0))
    draw = ImageDraw.Draw(shell)
    draw.rounded_rectangle((0, 0, shell.width, shell.height), radius=118, fill=(13, 18, 28, 255))
    draw.rounded_rectangle((14, 14, shell.width - 14, shell.height - 14), radius=105, fill=(255, 255, 255, 255))

    shot = Image.open(path).convert("RGBA")
    screen = cover(shot, (phone_w, phone_h), y_bias)
    screen.putalpha(mask_round((phone_w, phone_h), 88))
    shell.alpha_composite(screen, (pad, pad))

    island_w = 220
    island_h = 42
    ix = shell.width // 2 - island_w // 2
    iy = 56
    draw.rounded_rectangle((ix, iy, ix + island_w, iy + island_h), radius=22, fill=(5, 7, 12, 235))
    ar = rgb(accent)
    draw.ellipse((ix + island_w - 42, iy + 12, ix + island_w - 18, iy + 36), fill=(*ar, 220))
    return shell


def paste_rotated(base: Image.Image, layer: Image.Image, center: tuple[int, int], angle: float) -> None:
    rotated = layer.rotate(angle, expand=True, resample=Image.Resampling.BICUBIC)
    base.alpha_composite(rotated, (center[0] - rotated.width // 2, center[1] - rotated.height // 2))


def draw_glow(base: Image.Image, accent: str) -> None:
    ar = rgb(accent)
    glow = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(glow)
    draw.ellipse((-250, 520, 540, 1360), fill=(*ar, 42))
    draw.ellipse((760, 80, 1530, 860), fill=(255, 255, 255, 170))
    draw.ellipse((590, 1690, 1540, 2860), fill=(*ar, 46))
    base.alpha_composite(glow.filter(ImageFilter.GaussianBlur(100)))


def draw_text_block(base: Image.Image, spec: dict) -> None:
    draw = ImageDraw.Draw(base)
    dark = (10, 16, 28)
    muted = (77, 90, 108)
    ar = rgb(spec["accent"])

    icon = Image.open(ICON).convert("RGBA").resize((66, 66), Image.Resampling.LANCZOS)
    base.alpha_composite(icon, (96, 82))
    draw.text((178, 94), "JobPal", font=font(38, True), fill=dark)
    draw.rounded_rectangle((96, 184, 250, 224), radius=20, fill=(*ar, 255))
    draw.text((120, 190), "求职助手", font=font(22, True), fill=(255, 255, 255))

    y = 286
    for line in spec["title"].split("\n"):
        draw.text((96, y), line, font=font(104, True), fill=dark)
        y += 120
    draw.text((100, y + 32), spec["subtitle"], font=font(39), fill=muted)


def make_poster(spec: dict) -> Image.Image:
    base = gradient(*spec["bg"])
    draw_glow(base, spec["accent"])

    draw = ImageDraw.Draw(base)
    panel_y = 650
    panel_h = 2140
    draw.rounded_rectangle((58, panel_y, W - 58, panel_y + panel_h), radius=104, fill=(255, 255, 255, 122), outline=(226, 232, 240, 180), width=2)

    # Very light product-stage lines, kept subtle so the screenshot remains dominant.
    line_color = (*rgb(spec["accent"]), 22)
    for i in range(8):
        x = 112 + i * 155
        draw.line((x, panel_y + 70, x - 190, H - 150), fill=line_color, width=2)
    for y in range(panel_y + 170, H - 190, 170):
        draw.line((62, y, W - 62, y), fill=line_color, width=1)

    draw_text_block(base, spec)

    phone = phone_frame(spec["shot"], spec["accent"], spec["crop"])
    shadow = Image.new("RGBA", phone.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((26, 26, shadow.width - 26, shadow.height - 26), radius=112, fill=(15, 23, 42, 80))
    shadow = shadow.filter(ImageFilter.GaussianBlur(36))

    center_x = 750 if spec["angle"] < 0 else 570
    center_y = 1945
    paste_rotated(base, shadow, (center_x + 16, center_y + 38), spec["angle"])
    paste_rotated(base, phone, (center_x, center_y), spec["angle"])

    # Crop by canvas naturally: the lower phone extends out of frame, making the app UI feel large.
    return base.convert("RGB")


def contact_sheet(paths: list[Path]) -> None:
    sheet = Image.new("RGB", (1600, 1160), (248, 250, 252))
    draw = ImageDraw.Draw(sheet)
    draw.text((48, 42), "JobPal App Store clean version", font=font(50, True), fill=(15, 23, 42))
    draw.text((48, 104), "大截图、少文字、直接讲功能。单图尺寸 1320 x 2868。", font=font(28), fill=(71, 85, 105))
    for index, path in enumerate(paths):
        img = Image.open(path).convert("RGB")
        thumb = cover(img, (214, 465), 0)
        x = 48 + (index % 6) * 255
        y = 180 + (index // 6) * 540
        sheet.paste(thumb, (x, y))
        draw.rounded_rectangle((x - 2, y - 2, x + 216, y + 467), radius=12, outline=(203, 213, 225), width=2)
        draw.text((x, y + 482), path.name, font=font(22), fill=(71, 85, 105))
    sheet.save(OUT / "preview_contact_sheet.jpg", quality=95)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    paths: list[Path] = []
    for spec in POSTERS:
        image = make_poster(spec)
        out = OUT / spec["file"]
        image.save(out, quality=96)
        paths.append(out)
    contact_sheet(paths)
    print(f"generated {len(paths)} clean posters in {OUT}")


if __name__ == "__main__":
    main()
