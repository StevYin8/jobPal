from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont


ROOT = Path("/Users/stev/Projects/jobPal")
SCREENSHOT_DIR = Path("/Users/stev/.openclaw/shared-file/Jobpal/shared/Jobpal 资源/JobPal截图")
OUT = ROOT / "artifacts/appstore_jobpal_20260521_premium"
ICON = ROOT / "JobPal-Ios/JobPal/Assets.xcassets/AppIcon.appiconset/AppIcon1024x1024.png"
FONT = Path("/System/Library/Fonts/Hiragino Sans GB.ttc")

W = 1320
H = 2868

POSTERS = [
    ("01_track.png", "投递进度\n一眼看清", "不用表格，也能管好所有申请", SCREENSHOT_DIR / "首页.jpg", "#2563EB", "#15B8A6", -2.5, 720),
    ("02_find.png", "岗位太多\n先看匹配的", "城市、学历、经验，快速筛掉不合适", SCREENSHOT_DIR / "发现职位.png", "#0EA5E9", "#2563EB", 2.5, 600),
    ("03_ai_resume.png", "AI 改简历\n直接按岗位来", "围绕目标岗位，优化你的简历表达", SCREENSHOT_DIR / "AI简历助手.png", "#7C3AED", "#EC4899", -2.5, 720),
    ("04_detail.png", "每个岗位\n单独跟进", "进度、薪资、地点、面试记录放一起", SCREENSHOT_DIR / "职位详情.png", "#059669", "#2563EB", 2.5, 600),
    ("05_calendar.png", "面试安排\n不再撞车", "每一场面试，都放进清楚的时间线", SCREENSHOT_DIR / "面试日历.jpg", "#0284C7", "#22C55E", -2.0, 710),
    ("06_data.png", "哪里卡住\n数据告诉你", "投递、反馈、面试转化全部看清", SCREENSHOT_DIR / "求职分析.png", "#4F46E5", "#F59E0B", 2.5, 600),
]


def rgb(v: str) -> tuple[int, int, int]:
    v = v.lstrip("#")
    return tuple(int(v[i : i + 2], 16) for i in (0, 2, 4))


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT), size=size, index=1 if bold else 0)


def cover(img: Image.Image, size: tuple[int, int]) -> Image.Image:
    src = img.width / img.height
    dst = size[0] / size[1]
    if src > dst:
        nh = size[1]
        nw = round(nh * src)
    else:
        nw = size[0]
        nh = round(nw / src)
    resized = img.resize((nw, nh), Image.Resampling.LANCZOS)
    left = max(0, (nw - size[0]) // 2)
    return resized.crop((left, 0, left + size[0], size[1]))


def round_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size[0], size[1]), radius=radius, fill=255)
    return mask


def vertical_gradient(size: tuple[int, int], top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    img = Image.new("RGBA", size)
    px = img.load()
    for y in range(size[1]):
        t = y / max(1, size[1] - 1)
        for x in range(size[0]):
            px[x, y] = tuple(round(top[i] * (1 - t) + bottom[i] * t) for i in range(3)) + (255,)
    return img


def draw_stage(base: Image.Image, accent: str, accent2: str) -> None:
    d = ImageDraw.Draw(base)
    a = rgb(accent)
    b = rgb(accent2)
    stage_y = 690
    stage_h = H - stage_y + 120
    stage = vertical_gradient((W - 88, stage_h), (250, 252, 255), (236, 244, 255))
    mask = round_mask((W - 88, stage_h), 92)
    base.paste(stage, (44, stage_y), mask)
    d.rounded_rectangle((44, stage_y, W - 44, H + 120), radius=92, outline=(226, 232, 240), width=2)

    # Intentional color blocks at the edges only. They add energy without becoming "background patterns".
    d.polygon([(44, 1130), (280, 1050), (220, H), (44, H)], fill=(*a, 232))
    d.polygon([(W - 44, 875), (1012, 940), (1085, H), (W - 44, H)], fill=(*b, 232))
    d.polygon([(44, 1670), (255, 1608), (230, 1865), (44, 1925)], fill=(*b, 220))
    d.polygon([(W - 44, 1410), (1090, 1470), (1115, 1715), (W - 44, 1660)], fill=(*a, 220))


def make_phone(path: Path, accent: str) -> Image.Image:
    phone_w = 1148
    phone_h = 2495
    pad = 34
    phone = Image.new("RGBA", (phone_w + pad * 2, phone_h + pad * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(phone)
    d.rounded_rectangle((0, 0, phone.width, phone.height), radius=128, fill=(10, 15, 25, 255))
    d.rounded_rectangle((14, 14, phone.width - 14, phone.height - 14), radius=114, fill=(255, 255, 255, 255))
    screen = cover(Image.open(path).convert("RGBA"), (phone_w, phone_h))
    screen.putalpha(round_mask((phone_w, phone_h), 94))
    phone.alpha_composite(screen, (pad, pad))
    island_w = 238
    island_h = 44
    ix = phone.width // 2 - island_w // 2
    iy = 58
    d.rounded_rectangle((ix, iy, ix + island_w, iy + island_h), radius=24, fill=(5, 7, 12, 238))
    d.ellipse((ix + island_w - 44, iy + 12, ix + island_w - 18, iy + 38), fill=(*rgb(accent), 230))
    return phone


def paste_rotated(base: Image.Image, layer: Image.Image, center: tuple[int, int], angle: float) -> None:
    rotated = layer.rotate(angle, expand=True, resample=Image.Resampling.BICUBIC)
    base.alpha_composite(rotated, (center[0] - rotated.width // 2, center[1] - rotated.height // 2))


def draw_header(base: Image.Image, title: str, subtitle: str, accent: str) -> None:
    d = ImageDraw.Draw(base)
    dark = (8, 13, 24)
    muted = (71, 85, 105)
    icon = Image.open(ICON).convert("RGBA").resize((70, 70), Image.Resampling.LANCZOS)
    base.alpha_composite(icon, (88, 70))
    d.text((178, 84), "JobPal", font=font(42, True), fill=dark)
    d.rounded_rectangle((88, 178, 254, 224), radius=23, fill=rgb(accent))
    d.text((116, 185), "求职助手", font=font(24, True), fill=(255, 255, 255))
    y = 278
    for line in title.split("\n"):
        d.text((86, y), line, font=font(112, True), fill=dark)
        y += 128
    d.text((92, y + 24), subtitle, font=font(43), fill=muted)


def draw_phone(base: Image.Image, path: Path, accent: str, angle: float, cx: int) -> None:
    phone = make_phone(path, accent)
    shadow = Image.new("RGBA", phone.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((26, 26, shadow.width - 26, shadow.height - 26), radius=122, fill=(15, 23, 42, 100))
    shadow = shadow.filter(ImageFilter.GaussianBlur(42))
    center = (cx, 2025)
    paste_rotated(base, shadow, (center[0] + 18, center[1] + 42), angle)
    paste_rotated(base, phone, center, angle)


def make_poster(spec: tuple) -> Image.Image:
    filename, title, subtitle, shot, accent, accent2, angle, cx = spec
    base = Image.new("RGBA", (W, H), (248, 250, 252, 255))
    d = ImageDraw.Draw(base)
    d.rectangle((0, 0, W, 690), fill=(255, 255, 255, 255))
    draw_stage(base, accent, accent2)
    draw_header(base, title, subtitle, accent)
    draw_phone(base, shot, accent, angle, cx)
    return base.convert("RGB")


def make_contact_sheet(paths: list[Path]) -> None:
    sheet = Image.new("RGB", (1600, 1160), (248, 250, 252))
    d = ImageDraw.Draw(sheet)
    d.text((48, 42), "JobPal App Store premium", font=font(50, True), fill=(15, 23, 42))
    d.text((48, 104), "无格子、无圆圈；顶部干净，截图巨大，边缘色块增强点击欲。单图 1320 x 2868。", font=font(28), fill=(71, 85, 105))
    for i, path in enumerate(paths):
        thumb = cover(Image.open(path).convert("RGB"), (214, 465))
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
        image = make_poster(spec)
        path = OUT / spec[0]
        image.save(path, quality=96)
        paths.append(path)
    make_contact_sheet(paths)
    print(f"generated {len(paths)} posters in {OUT}")


if __name__ == "__main__":
    main()
