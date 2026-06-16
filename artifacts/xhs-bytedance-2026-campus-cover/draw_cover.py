from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageFilter


OUT = Path(__file__).with_name("cover.png")
W, H = 1080, 1440
FONT = "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc"


def font(size: int, index: int = 0) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT, size=size, index=index)


def rounded(draw: ImageDraw.ImageDraw, box, radius, fill, outline=None, width=1):
    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=width)


def gradient(size, c1, c2, c3=None):
    img = Image.new("RGB", size, c1)
    px = img.load()
    w, h = size
    if c3 is None:
        c3 = c2
    for y in range(h):
        for x in range(w):
            t = (x / max(1, w - 1) + y / max(1, h - 1)) / 2
            if t < 0.5:
                k = t * 2
                a, b = c1, c2
            else:
                k = (t - 0.5) * 2
                a, b = c2, c3
            px[x, y] = tuple(round(a[i] * (1 - k) + b[i] * k) for i in range(3))
    return img


def shadow_card(base, box, radius, fill):
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.rounded_rectangle(box, radius=radius, fill=(20, 33, 61, 31))
    layer = layer.filter(ImageFilter.GaussianBlur(16))
    base.alpha_composite(layer, (0, 18))
    ImageDraw.Draw(base).rounded_rectangle(box, radius=radius, fill=fill)


def chip(draw, x, y, w, text, fill, fg=(255, 255, 255), size=25):
    rounded(draw, (x, y, x + w, y + 58), 29, fill)
    bbox = draw.textbbox((0, 0), text, font=font(size))
    draw.text((x + w / 2 - (bbox[2] - bbox[0]) / 2, y + 29 - (bbox[3] - bbox[1]) / 2 - 3), text, font=font(size), fill=fg)


def text(draw, xy, s, size, fill, anchor=None):
    draw.text(xy, s, font=font(size), fill=fill, anchor=anchor)


def main():
    base = gradient((W, H), (255, 248, 240), (247, 251, 255), (238, 250, 246)).convert("RGBA")
    draw = ImageDraw.Draw(base)

    draw.pieslice((770, -20, 1102, 312), 0, 360, fill=(255, 215, 203, 184))
    draw.pieslice((-92, 1038, 348, 1478), 0, 360, fill=(216, 244, 234, 218))
    draw.pieslice((798, 1078, 1098, 1378), 0, 360, fill=(220, 236, 255, 189))
    draw.polygon([(0, 0), (1080, 0), (1080, 202), (875, 118), (680, 189), (504, 124), (324, 58), (170, 88), (0, 172)], fill=(255, 255, 255, 168))

    text(draw, (58, 46), "字节跳动 2026届校招", 25, (102, 112, 133))
    chip(draw, 58, 114, 226, "现在还在面", (23, 33, 47))
    chip(draw, 304, 114, 188, "滚动招聘", (255, 86, 48))

    text(draw, (58, 196), "字节校招", 96, (17, 24, 39))
    text(draw, (58, 296), "扩招中！", 96, (17, 24, 39))

    # Main metric block.
    block = gradient((532, 142), (255, 61, 46), (255, 138, 31)).convert("RGBA")
    mask = Image.new("L", (532, 142), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 532, 142), radius=28, fill=255)
    base.paste(block, (58, 450), mask)
    draw = ImageDraw.Draw(base)
    text(draw, (94, 486), "5000+ 岗位", 37, (255, 255, 255))
    text(draw, (94, 536), "比去年 4000+ 明显扩招", 31, (255, 247, 237))
    draw.polygon([(463, 480), (528, 480), (528, 544), (548, 544), (496, 576), (444, 544), (463, 544)], fill=(255, 255, 255, 56))

    shadow_card(base, (58, 650, 1022, 1120), 34, (255, 255, 255, 255))
    draw = ImageDraw.Draw(base)
    draw.rounded_rectangle((58, 650, 1022, 738), radius=34, fill=(255, 241, 237))
    draw.rectangle((58, 704, 1022, 738), fill=(255, 241, 237))
    text(draw, (96, 692), "这轮机会有多大？", 36, (217, 45, 32))

    rows = [
        ("1", (255, 86, 48), "研发岗 +23%", "算法 / 前端 / 客户端增幅最猛"),
        ("2", (21, 94, 239), "非研发 1500+ 人", "产品 / 运营 / 设计 / 销售等都开放"),
        ("3", (18, 161, 132), "产品岗 offer 翻倍", "想冲产品经理，今年别错过窗口"),
    ]
    for i, (num, color, title, sub) in enumerate(rows):
        y = 776 + i * 112
        draw.ellipse((100, y, 160, y + 60), fill=(*color, 36))
        draw.text((130, y + 31), num, font=font(30), fill=color, anchor="mm")
        text(draw, (184, y + 2), title, 34, (17, 24, 39))
        text(draw, (184, y + 44), sub, 25, (102, 112, 133))

    rounded(draw, (58, 1162, 1022, 1280), 30, (23, 33, 47))
    text(draw, (94, 1190), "适合 2025.9 - 2026.8 毕业应届生", 30, (255, 255, 255))
    text(draw, (94, 1232), "投递入口：job.toutiao.com", 25, (208, 213, 221))
    chip(draw, 782, 1192, 188, "别再等了", (21, 94, 239))

    draw.line((58, 1340, 1022, 1340), fill=(216, 222, 233), width=2)
    text(draw, (58, 1360), "薪资/规模按行业口径整理，投递以官网最新为准", 24, (102, 112, 133))
    draw.text((1022, 1384), "Jobpal 求职记", font=font(24), fill=(23, 33, 47), anchor="ra")

    base.convert("RGB").save(OUT, quality=96)
    print(OUT)


if __name__ == "__main__":
    main()
