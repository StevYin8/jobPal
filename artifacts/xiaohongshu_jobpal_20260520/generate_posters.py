from __future__ import annotations

import math
import textwrap
from pathlib import Path
from typing import Iterable

from PIL import Image, ImageDraw, ImageFilter, ImageFont


OUT = Path(__file__).resolve().parent
W, H = 1080, 1440
M = 74

FONT_REG = next(
    p
    for p in [
        "/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc",
        "/System/Library/Fonts/Hiragino Sans GB.ttc",
        "/System/Library/Fonts/Supplemental/Songti.ttc",
    ]
    if Path(p).exists()
)
FONT_BOLD = FONT_REG


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    # PingFang.ttc index 0 is regular enough for body; index 8 tends to be semibold
    index = 8 if bold and "PingFang.ttc" in FONT_REG else 3 if "PingFang.ttc" in FONT_REG else 0
    return ImageFont.truetype(FONT_BOLD if bold else FONT_REG, size=size, index=index)


F_TITLE = font(92, True)
F_TITLE2 = font(72, True)
F_H2 = font(48, True)
F_H3 = font(36, True)
F_BODY = font(31)
F_BODY_B = font(31, True)
F_SMALL = font(24)
F_SMALL_B = font(24, True)
F_TAG = font(23, True)
F_NUM = font(62, True)


def rounded(draw: ImageDraw.ImageDraw, box, r, fill, outline=None, width=1):
    draw.rounded_rectangle(box, radius=r, fill=fill, outline=outline, width=width)


def shadow_card(img: Image.Image, box, radius=34, fill=(255, 255, 255), shadow=(20, 29, 48, 38)):
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    x1, y1, x2, y2 = box
    d.rounded_rectangle((x1 + 8, y1 + 12, x2 + 8, y2 + 12), radius=radius, fill=shadow)
    layer = layer.filter(ImageFilter.GaussianBlur(20))
    img.alpha_composite(layer)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(box, radius=radius, fill=fill)


def text_size(draw: ImageDraw.ImageDraw, text: str, fnt) -> tuple[int, int]:
    b = draw.textbbox((0, 0), text, font=fnt)
    return b[2] - b[0], b[3] - b[1]


def fit_text(draw: ImageDraw.ImageDraw, text: str, max_w: int, start_size: int, bold=False, min_size=18):
    size = start_size
    while size >= min_size:
        f = font(size, bold)
        if text_size(draw, text, f)[0] <= max_w:
            return f
        size -= 1
    return font(min_size, bold)


def draw_wrapped(draw, xy, text, fnt, fill, max_width, line_gap=8, max_lines=None):
    x, y = xy
    lines: list[str] = []
    current = ""
    for ch in text:
        trial = current + ch
        if ch == "\n":
            lines.append(current)
            current = ""
            continue
        if text_size(draw, trial, fnt)[0] <= max_width:
            current = trial
        else:
            if current:
                lines.append(current)
            current = ch
    if current:
        lines.append(current)
    if max_lines and len(lines) > max_lines:
        lines = lines[:max_lines]
        while text_size(draw, lines[-1] + "...", fnt)[0] > max_width and len(lines[-1]) > 1:
            lines[-1] = lines[-1][:-1]
        lines[-1] += "..."
    for line in lines:
        draw.text((x, y), line, font=fnt, fill=fill)
        y += fnt.size + line_gap
    return y


def gradient_bg(c1, c2, accent=(255, 116, 81)):
    img = Image.new("RGBA", (W, H), c1)
    pix = img.load()
    for y in range(H):
        t = y / (H - 1)
        for x in range(W):
            s = (x / (W - 1)) * 0.24
            p = min(1, t * 0.86 + s)
            col = tuple(int(c1[i] * (1 - p) + c2[i] * p) for i in range(3)) + (255,)
            pix[x, y] = col
    d = ImageDraw.Draw(img)
    # restrained editorial shapes, not decorative orbs
    d.polygon([(0, 0), (W, 0), (W, 190), (0, 300)], fill=(*accent, 40))
    d.polygon([(0, H - 280), (W, H - 420), (W, H), (0, H)], fill=(20, 31, 55, 28))
    return img


def header(draw, page_no, title, subtitle, color=(255, 91, 75)):
    rounded(draw, (M, 58, M + 180, 98), 20, fill=color)
    draw.text((M + 22, 65), f"JOBPAL · 0{page_no}", font=F_TAG, fill=(255, 255, 255))
    draw.text((M, 126), title, font=F_TITLE2, fill=(27, 31, 45))
    draw_wrapped(draw, (M, 216), subtitle, F_BODY, (71, 78, 96), W - 2 * M, line_gap=8)


def footer(draw, note="信息以企业官网/招聘平台实时页面为准，补录岗位招满即止"):
    draw.line((M, H - 96, W - M, H - 96), fill=(223, 228, 236), width=2)
    draw.text((M, H - 72), note, font=F_SMALL, fill=(112, 120, 137))
    draw.text((W - M - 142, H - 72), "@JobPal", font=F_SMALL_B, fill=(255, 91, 75))


def pill(draw, xy, text, fill, fg=(255, 255, 255), pad_x=20, pad_y=9):
    x, y = xy
    tw, th = text_size(draw, text, F_TAG)
    rounded(draw, (x, y, x + tw + pad_x * 2, y + th + pad_y * 2 + 2), 22, fill=fill)
    draw.text((x + pad_x, y + pad_y - 1), text, font=F_TAG, fill=fg)
    return x + tw + pad_x * 2


def mini_icon(draw, cx, cy, kind, color):
    if kind == "calendar":
        rounded(draw, (cx - 28, cy - 26, cx + 28, cy + 30), 10, fill=(255, 255, 255), outline=color, width=4)
        draw.line((cx - 28, cy - 10, cx + 28, cy - 10), fill=color, width=4)
        draw.rectangle((cx - 15, cy + 2, cx - 5, cy + 12), fill=color)
        draw.rectangle((cx + 7, cy + 2, cx + 17, cy + 12), fill=color)
    elif kind == "bot":
        rounded(draw, (cx - 32, cy - 22, cx + 32, cy + 26), 16, fill=(255, 255, 255), outline=color, width=4)
        draw.ellipse((cx - 16, cy - 6, cx - 4, cy + 6), fill=color)
        draw.ellipse((cx + 4, cy - 6, cx + 16, cy + 6), fill=color)
        draw.line((cx, cy - 22, cx, cy - 42), fill=color, width=4)
        draw.ellipse((cx - 7, cy - 50, cx + 7, cy - 36), fill=color)
    elif kind == "building":
        rounded(draw, (cx - 28, cy - 36, cx + 28, cy + 34), 8, fill=(255, 255, 255), outline=color, width=4)
        for ix in [-14, 6]:
            for iy in [-20, -2, 16]:
                draw.rectangle((cx + ix, cy + iy, cx + ix + 9, cy + iy + 9), fill=color)
    elif kind == "send":
        draw.polygon([(cx - 34, cy + 26), (cx + 38, cy - 2), (cx - 34, cy - 30), (cx - 18, cy - 2)], fill=color)


def cover():
    img = gradient_bg((255, 247, 238), (238, 245, 255), accent=(255, 91, 75))
    d = ImageDraw.Draw(img)
    pill(d, (M, 72), "2026届 · 5月下旬可投", (255, 91, 75), pad_x=28)
    d.text((M, 146), "春招", font=font(132, True), fill=(24, 28, 41))
    d.text((M, 278), "根本没结束", font=font(104, True), fill=(24, 28, 41))
    draw_wrapped(d, (M, 410), "别躺平等秋招。5月下旬还有互联网、机器人、央国企、制造业补录窗口。", F_H3, (75, 84, 103), W - 2 * M, line_gap=14)

    shadow_card(img, (M, 575, W - M, 1050), radius=36, fill=(255, 255, 255))
    d = ImageDraw.Draw(img)
    stats = [
        ("5/31", "字节 / 小米 / 美团\n仍有批次截止"),
        ("215.8%", "人形机器人岗位需求\n同比增长参考值"),
        ("40万+", "机器人相关岗位\n平均年薪参考"),
    ]
    x = M + 44
    for i, (num, label) in enumerate(stats):
        y = 622 + i * 138
        draw = d
        rounded(draw, (x, y, x + 178, y + 96), 26, fill=(255, 243, 238))
        f = fit_text(draw, num, 148, 50, True)
        tw, th = text_size(draw, num, f)
        draw.text((x + 89 - tw / 2, y + 48 - th / 2 - 2), num, font=f, fill=(255, 91, 75))
        draw_wrapped(draw, (x + 214, y + 7), label, F_BODY_B, (38, 45, 62), W - M - (x + 214) - 34, line_gap=7)

    rounded(d, (M, 1118, W - M, 1265), 30, fill=(31, 42, 66))
    d.text((M + 34, 1148), "今天就做一件事", font=F_H3, fill=(255, 255, 255))
    d.text((M + 34, 1201), "刷官网/公众号补录区，合适岗位立刻投", font=F_BODY_B, fill=(255, 221, 161))
    footer(d)
    img.save(OUT / "01_cover_spring_recruiting.png")


def company_card(draw, box, name, deadline, roles, note, accent):
    x1, y1, x2, y2 = box
    rounded(draw, box, 28, fill=(255, 255, 255))
    rounded(draw, (x1, y1, x1 + 14, y2), 7, fill=accent)
    draw.text((x1 + 34, y1 + 26), name, font=F_H3, fill=(28, 33, 48))
    rounded(draw, (x2 - 190, y1 + 28, x2 - 32, y1 + 72), 22, fill=accent)
    draw.text((x2 - 164, y1 + 38), deadline, font=F_TAG, fill=(255, 255, 255))
    draw.text((x1 + 34, y1 + 89), roles, font=F_BODY, fill=(65, 73, 92))
    draw.text((x1 + 34, y1 + 133), note, font=F_SMALL, fill=(122, 130, 146))


def internet():
    img = gradient_bg((246, 249, 255), (255, 246, 238), accent=(45, 137, 255))
    d = ImageDraw.Draw(img)
    header(d, 2, "互联网大厂末班车", "5月不是空窗期，先看还没关的批次，再看补录入口。", (45, 137, 255))
    y0 = 350
    cards = [
        ("字节跳动", "至5/31", "技术 / 产品 / 运营 / 设计", "校招官网仍可查岗位，注意每人投递次数"),
        ("小米集团", "至5/31", "16大职类 + AI人才专项", "研发、产品、供应链、市场等方向"),
        ("美团", "至5/31", "算法 / 物流 / 市场 / 职能", "主批后仍看补录，城市与岗位会动态变化"),
        ("京东", "补录中", "县域业务 / 供应链 / 电商运营", "延长或补招岗位以官网实时入口为准"),
    ]
    accents = [(45, 137, 255), (255, 91, 75), (255, 174, 51), (40, 184, 119)]
    for i, item in enumerate(cards):
        company_card(d, (M, y0 + i * 188, W - M, y0 + i * 188 + 156), *item, accents[i])

    rounded(d, (M, 1138, W - M, 1275), 30, fill=(255, 255, 255))
    mini_icon(d, M + 64, 1208, "calendar", (45, 137, 255))
    d.text((M + 120, 1172), "投递提醒", font=F_H3, fill=(27, 31, 45))
    d.text((M + 120, 1226), "别等截止日：岗位招满会提前关闭", font=F_BODY_B, fill=(255, 91, 75))
    footer(d)
    img.save(OUT / "02_internet_last_call.png")


def robot_row(draw, y, company, role, pay, accent):
    rounded(draw, (M, y, W - M, y + 122), 26, fill=(255, 255, 255))
    mini_icon(draw, M + 56, y + 65, "bot", accent)
    draw.text((M + 118, y + 25), company, font=F_H3, fill=(27, 31, 45))
    draw.text((M + 118, y + 74), role, font=F_SMALL, fill=(85, 94, 112))
    fw = fit_text(draw, pay, 230, 31, True)
    tw, th = text_size(draw, pay, fw)
    rounded(draw, (W - M - tw - 52, y + 38, W - M - 24, y + 88), 25, fill=(255, 243, 238))
    draw.text((W - M - tw - 38, y + 47), pay, font=fw, fill=(255, 91, 75))


def robots():
    img = gradient_bg((244, 253, 250), (247, 248, 255), accent=(32, 177, 138))
    d = ImageDraw.Draw(img)
    header(d, 3, "具身智能正在抢人", "自动化、机械、嵌入式、机器人、算法方向，5月仍有校招/社招窗口。", (32, 177, 138))
    shadow_card(img, (M, 330, W - M, 535), radius=34, fill=(28, 39, 61))
    d = ImageDraw.Draw(img)
    d.text((M + 38, 362), "赛道热度参考", font=F_H3, fill=(255, 255, 255))
    d.text((M + 38, 418), "人形机器人招聘需求同比 +215.8%", font=F_BODY_B, fill=(255, 222, 155))
    d.text((M + 38, 469), "相关岗位平均年薪约 40.6 万", font=F_BODY_B, fill=(189, 232, 219))

    rows = [
        ("华为具身智能", "具身执行 / 大模型规划 / Agent", "看BOSS/官网"),
        ("宇树科技", "算法 / 运动控制 / 嵌入式", "25K-50K*13"),
        ("地平线机器人", "高级算法工程师等", "35K-55K*15"),
        ("千寻智能 Spirit AI", "算法 / ML infra / 运控 / 机械", "2026校招"),
        ("中兴等硬科技厂商", "机器人 / AI终端 / 嵌入式", "持续补人"),
    ]
    accents = [(32, 177, 138), (45, 137, 255), (255, 91, 75), (123, 97, 255), (255, 174, 51)]
    for i, row in enumerate(rows):
        robot_row(d, 590 + i * 132, *row, accents[i])

    rounded(d, (M, 1268, W - M, 1330), 24, fill=(230, 248, 242))
    d.text((M + 28, 1285), "杭州已于5月1日施行具身智能机器人产业促进条例", font=F_SMALL_B, fill=(32, 133, 102))
    footer(d, "薪资为公开招聘页/报道参考，具体以岗位页为准")
    img.save(OUT / "03_embodied_ai_robotics.png")


def state_owned():
    img = gradient_bg((255, 249, 241), (243, 248, 255), accent=(255, 174, 51))
    d = ImageDraw.Draw(img)
    header(d, 4, "央国企补录别错过", "不只技术岗。5月补录常见方向覆盖运营、营销、财务、行政、基层项目等。", (255, 150, 36))
    grid = [
        ("国家电网", "二批/补录关注\n电气、通信、财会等"),
        ("中国烟草", "省份分批发布\n岗位差异很大"),
        ("国家能源集团", "能源、电力、工程\n部分岗位补招"),
        ("三大运营商", "市场、政企、网络\n校招与实习入口"),
        ("地方城投", "区属国企、城建\n关注本地公众号"),
        ("制造业国企", "研发、生产、营销\n部分免笔试"),
    ]
    x_gap, y_gap = 28, 28
    cw = (W - 2 * M - x_gap) // 2
    ch = 176
    for i, (name, desc) in enumerate(grid):
        x = M + (i % 2) * (cw + x_gap)
        y = 350 + (i // 2) * (ch + y_gap)
        rounded(d, (x, y, x + cw, y + ch), 28, fill=(255, 255, 255))
        mini_icon(d, x + 54, y + 62, "building", (255, 150, 36))
        d.text((x + 104, y + 34), name, font=F_H3, fill=(27, 31, 45))
        draw_wrapped(d, (x + 32, y + 96), desc, F_SMALL, (85, 94, 112), cw - 64, line_gap=6)

    rounded(d, (M, 1010, W - M, 1218), 34, fill=(31, 42, 66))
    d.text((M + 38, 1044), "搜索关键词", font=F_H3, fill=(255, 255, 255))
    keys = ["2026届补录", "春招递补", "二批招聘", "校招追加", "属地国企"]
    x = M + 38
    y = 1110
    for key in keys:
        w = pill(d, (x, y), key, (255, 255, 255), fg=(31, 42, 66), pad_x=18, pad_y=8)
        x = w + 12
        if x > W - M - 150:
            x = M + 38
            y += 54

    footer(d, "央国企批次强地域差异，优先看官网与本地人社/国资公众号")
    img.save(OUT / "04_state_owned_makeup.png")


def action():
    img = gradient_bg((247, 250, 255), (255, 246, 241), accent=(255, 91, 75))
    d = ImageDraw.Draw(img)
    header(d, 5, "今天就这样投", "5月下旬拼的是速度和匹配度，不是等一个完美岗位。", (255, 91, 75))

    steps = [
        ("1", "每天30分钟", "官网校招页 + 招聘公众号 + BOSS/牛客/应届生补录区"),
        ("2", "先投再优化", "匹配60%就投，别把时间耗在反复改一版简历"),
        ("3", "按行业建清单", "互联网、机器人、央国企、制造业分开记录截止时间"),
        ("4", "看到合适立刻投", "补录岗常常招满即关，别卡最后一天"),
    ]
    for i, (num, title, desc) in enumerate(steps):
        y = 346 + i * 182
        rounded(d, (M, y, W - M, y + 148), 30, fill=(255, 255, 255))
        rounded(d, (M + 30, y + 30, M + 104, y + 104), 24, fill=(255, 91, 75))
        d.text((M + 55, y + 39), num, font=F_H3, fill=(255, 255, 255))
        d.text((M + 130, y + 28), title, font=F_H3, fill=(27, 31, 45))
        draw_wrapped(d, (M + 130, y + 81), desc, F_BODY, (82, 90, 108), W - M - (M + 130) - 34, line_gap=7)

    rounded(d, (M, 1098, W - M, 1268), 34, fill=(255, 91, 75))
    mini_icon(d, M + 70, 1184, "send", (255, 255, 255))
    d.text((M + 130, 1134), "别等了，现在投", font=F_H2, fill=(255, 255, 255))
    d.text((M + 130, 1200), "收藏这组图，今晚把第一批投出去", font=F_BODY_B, fill=(255, 241, 225))
    footer(d, "投递前再核对岗位页截止时间、城市、专业与毕业年份要求")
    img.save(OUT / "05_action_guide.png")


def contact_sheet():
    files = [
        OUT / "01_cover_spring_recruiting.png",
        OUT / "02_internet_last_call.png",
        OUT / "03_embodied_ai_robotics.png",
        OUT / "04_state_owned_makeup.png",
        OUT / "05_action_guide.png",
    ]
    thumbs = []
    for f in files:
        im = Image.open(f).convert("RGB")
        im.thumbnail((216, 288))
        thumbs.append(im.copy())
    sheet = Image.new("RGB", (216 * 5 + 24 * 6, 288 + 48), (245, 247, 250))
    for i, im in enumerate(thumbs):
        x = 24 + i * (216 + 24)
        sheet.paste(im, (x, 24))
    sheet.save(OUT / "preview_contact_sheet.jpg", quality=94)


if __name__ == "__main__":
    cover()
    internet()
    robots()
    state_owned()
    action()
    contact_sheet()
    print(f"Generated posters in {OUT}")
