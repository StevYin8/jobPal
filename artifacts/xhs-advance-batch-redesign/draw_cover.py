from PIL import Image, ImageDraw, ImageFont, ImageFilter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "artifacts" / "xhs-advance-batch-redesign"
LOGO = ROOT / "JobPal-Ios" / "JobPal" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon1024x1024.png"
W, H = 1080, 1440

FONT = "/System/Library/Fonts/Hiragino Sans GB.ttc"
FONT_HEITI = "/System/Library/Fonts/STHeiti Medium.ttc"


def font(size, idx=0):
    try:
        return ImageFont.truetype(FONT, size, index=idx)
    except Exception:
        return ImageFont.truetype(FONT_HEITI, size)


def lerp(a, b, t):
    return int(a + (b - a) * t)


def gradient(size, c1, c2, c3):
    img = Image.new("RGB", size)
    pix = img.load()
    for y in range(size[1]):
        for x in range(size[0]):
            t = (x / size[0] + y / size[1]) / 2
            if t < 0.48:
                u = t / 0.48
                c = tuple(lerp(c1[i], c2[i], u) for i in range(3))
            else:
                u = (t - 0.48) / 0.52
                c = tuple(lerp(c2[i], c3[i], u) for i in range(3))
            pix[x, y] = c
    return img.convert("RGBA")


def rounded_rect(draw, box, r, fill, outline=None, width=1):
    draw.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)


def shadowed_round(base, box, r, fill, shadow=(20, 28, 45, 34), blur=18, offset=(0, 16)):
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    sx0, sy0, sx1, sy1 = box
    dx, dy = offset
    d.rounded_rectangle((sx0 + dx, sy0 + dy, sx1 + dx, sy1 + dy), radius=r, fill=shadow)
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    base.alpha_composite(layer)
    d = ImageDraw.Draw(base)
    d.rounded_rectangle(box, radius=r, fill=fill)


def pill(draw, x, y, w, h, fill, text, text_fill, fnt):
    draw.rounded_rectangle((x, y, x + w, y + h), radius=h // 2, fill=fill)
    bbox = draw.textbbox((0, 0), text, font=fnt)
    draw.text((x + w / 2 - (bbox[2] - bbox[0]) / 2, y + h / 2 - (bbox[3] - bbox[1]) / 2 - 3), text, fill=text_fill, font=fnt)


def paste_logo(base):
    logo = Image.open(LOGO).convert("RGBA").resize((76, 76), Image.LANCZOS)
    mask = Image.new("L", (76, 76), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle((0, 0, 76, 76), radius=18, fill=255)
    clipped = Image.new("RGBA", (76, 76), (0, 0, 0, 0))
    clipped.paste(logo, (0, 0), mask)
    base.alpha_composite(clipped, (58, 58))


def draw():
    img = gradient((W, H), (248, 251, 255), (255, 248, 239), (238, 252, 247))
    d = ImageDraw.Draw(img)

    d.ellipse((734, -58, 1114, 322), fill=(219, 234, 254, 218))
    d.ellipse((-160, 974, 360, 1494), fill=(204, 251, 241, 180))
    d.ellipse((782, 928, 1122, 1268), fill=(254, 215, 170, 148))
    d.pieslice((-120, -160, 1120, 470), 180, 360, fill=(255, 255, 255, 116))

    paste_logo(img)
    d.text((152, 68), "JobPal 求职记", fill=(17, 24, 39), font=font(30))
    d.text((152, 108), "提前批进度别再靠脑子记", fill=(102, 112, 133), font=font(22))

    pill(d, 58, 176, 226, 56, (255, 93, 56), "6月先动起来", (255, 255, 255), font(25))
    pill(d, 304, 176, 166, 56, (17, 24, 39), "秋招提前批", (255, 255, 255), font(25))

    title_font = font(94)
    d.text((58, 302), "提前批", fill=(17, 24, 39), font=title_font)
    d.text((58, 408), "不是9月", fill=(17, 24, 39), font=title_font)
    d.text((58, 514), "才开始", fill=(17, 24, 39), font=title_font)
    d.text((62, 666), "现在不做准备，9月很容易陪跑", fill=(102, 112, 133), font=font(34))

    card = (62, 732, 1018, 1180)
    shadowed_round(img, card, 30, (255, 255, 255, 255))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((62, 732, 1018, 816), radius=30, fill=(17, 24, 39))
    d.rectangle((62, 774, 1018, 816), fill=(17, 24, 39))
    d.text((98, 754), "6月先做这 5 件事", fill=(255, 255, 255), font=font(35))
    d.text((838, 760), "收藏照做", fill=(147, 197, 253), font=font(26))

    items = [
        ("1", "建提前批清单", "公司 / 岗位 / 内推 / 进度", (47, 107, 255), (243, 247, 255)),
        ("2", "改岗位版简历", "别再复用春招旧版", (249, 115, 22), (255, 247, 237)),
        ("3", "提前找内推", "先问节奏，别等开放", (20, 184, 166), (240, 253, 250)),
        ("4", "刷会考的题", "算法 / 行测 / 案例题", (124, 58, 237), (245, 243, 255)),
        ("5", "定投递节奏", "每天精投 3-5 家", (239, 68, 68), (254, 242, 242)),
    ]
    y = 856
    for num, main, sub, color, bg in items:
        d.rounded_rectangle((98, y, 982, y + 50), radius=16, fill=bg)
        d.ellipse((114, y + 9, 146, y + 41), fill=color)
        nb = d.textbbox((0, 0), num, font=font(20))
        d.text((130 - (nb[2] - nb[0]) / 2, y + 13), num, fill=(255, 255, 255), font=font(20))
        d.text((160, y + 10), main, fill=(17, 24, 39), font=font(27))
        d.text((410, y + 14), sub, fill=(102, 112, 133), font=font(22))
        y += 62

    shadowed_round(img, (62, 1220, 1018, 1316), 26, (24, 118, 230, 255), shadow=(20, 28, 45, 30), blur=10, offset=(0, 8))
    d = ImageDraw.Draw(img)
    for x in range(62, 1018):
        t = (x - 62) / 956
        col = (lerp(47, 20, t), lerp(107, 184, t), lerp(255, 166, t), 255)
        d.line((x, 1220, x, 1316), fill=col)
    d.rounded_rectangle((62, 1220, 1018, 1316), radius=26, outline=(255, 255, 255, 50), width=1)
    d.text((98, 1244), "用 JobPal 求职记追踪提前批", fill=(255, 255, 255), font=font(26))
    d.text((98, 1279), "投了哪家、进度到哪、谁内推，一眼看清", fill=(223, 254, 255), font=font(22))
    d.rounded_rectangle((806, 1247, 952, 1289), radius=21, fill=(255, 255, 255, 242))
    d.text((835, 1256), "别再漏投", fill=(19, 103, 232), font=font(22))

    d.text((62, 1376), "#秋招 #提前批 #2026秋招 #应届生找工作 #求职干货", fill=(102, 112, 133), font=font(23))

    out = OUT_DIR / "cover.png"
    img.save(out)
    print(out)


if __name__ == "__main__":
    draw()
