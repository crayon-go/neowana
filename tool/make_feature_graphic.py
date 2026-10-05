#!/usr/bin/env python3
"""Play Console 그래픽 이미지(1024x500)를 만든다.

별하늘 배경(글자·캐릭터 없는 그림, 힉스필드로 만든 원본)에 앱 이름과 문구를 왼쪽,
안내 마스코트(다온·연이·초롱·까치)를 오른쪽에 얹는다. 마스코트는 앱에 들어간
그림(`assets/mascot`) 그대로라 스토어와 앱이 같은 얼굴이다.

실행: python3 tool/make_feature_graphic.py --background <배경 PNG> [--output <PNG>]
"""

import argparse
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "store", "feature_graphic_1024x500.png")
MASCOT = os.path.join(ROOT, "assets", "mascot")
FONT_BOLD = os.path.join(ROOT, "assets", "fonts", "Pretendard-Bold.otf")
FONT_REG = os.path.join(ROOT, "assets", "fonts", "Pretendard-SemiBold.otf")

W, H = 1024, 500
GOLD = (227, 183, 120)
TEXT = (242, 241, 247)
DIM = (190, 190, 214)

# (그림, 높이, 가운데 x, 바닥 y) — 뒤에 있는 것부터 그린다. 연이 어깨의 까치가
# 옆 사람 얼굴을 가리지 않게 연이를 오른쪽 끝에 둔다.
CAST = [
    ("chorong_point", 268, 606, 482),
    ("yeoni_heart", 292, 876, 490),
    ("daon_wave", 286, 744, 494),
]


def cover(image, size):
    """비율을 지키며 꽉 채우고 가운데를 자른다."""
    w, h = size
    s = max(w / image.width, h / image.height)
    image = image.resize((round(image.width * s), round(image.height * s)), Image.LANCZOS)
    x = (image.width - w) // 2
    y = (image.height - h) // 2
    return image.crop((x, y, x + w, y + h))


def mascot(name, height):
    with Image.open(os.path.join(MASCOT, f"{name}.webp")) as source:
        image = source.convert("RGBA")
    image = image.crop(image.getbbox())
    width = round(image.width * height / image.height)
    return image.resize((width, height), Image.LANCZOS)


# 일본어판 글꼴: Pretendard에 가나가 없어 호스트(macOS)의 히라기노를 쓴다.
FONT_JA_BOLD = "/System/Library/Fonts/ヒラギノ角ゴシック W7.ttc"
FONT_JA_REG = "/System/Library/Fonts/ヒラギノ角ゴシック W5.ttc"


def compose(background, lang="ko"):
    with Image.open(background) as source:
        canvas = cover(source.convert("RGB"), (W, H)).convert("RGBA")

    # 글자 쪽을 살짝 어둡게 해 별빛 위에서도 읽히게 한다.
    shade = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shade).rectangle((0, 0, 560, H), fill=120)
    shade = shade.filter(ImageFilter.GaussianBlur(90))
    canvas = Image.composite(Image.new("RGBA", (W, H), (12, 12, 32, 255)), canvas, shade)

    # 마스코트 발밑의 은은한 빛. 하늘에 떠 있지 않고 서 있는 느낌을 준다.
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse((500, 430, 1000, 520), fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(28))
    canvas = Image.composite(Image.new("RGBA", (W, H), GOLD + (255,)), canvas, glow.point(lambda v: v // 3))

    for name, height, cx, bottom in CAST:
        image = mascot(name, height)
        canvas.alpha_composite(image, (cx - image.width // 2, bottom - image.height))

    d = ImageDraw.Draw(canvas)
    if lang == "ja":
        # 이름이 길어 두 줄로 쓰고 글자를 줄인다(마스코트를 가리지 않게).
        d.text((60, 136), "あなたとわたしの", font=ImageFont.truetype(FONT_JA_BOLD, 50), fill=TEXT)
        d.text((60, 198), "運勢", font=ImageFont.truetype(FONT_JA_BOLD, 64), fill=TEXT)
        d.text((62, 292), "四柱推命で見る、わたしとご縁", font=ImageFont.truetype(FONT_JA_REG, 28), fill=GOLD)
        d.text((62, 342), "今日の運勢・相性・タロット", font=ImageFont.truetype(FONT_JA_REG, 23), fill=DIM)
    else:
        d.text((72, 168), "너와 나의 운세", font=ImageFont.truetype(FONT_BOLD, 74), fill=TEXT)
        d.text((74, 270), "사주로 살펴보는 나와 인연", font=ImageFont.truetype(FONT_REG, 34), fill=GOLD)
        d.text((74, 326), "오늘의 운세 · 궁합 · 타로", font=ImageFont.truetype(FONT_REG, 27), fill=DIM)
    return canvas.convert("RGB")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--background", required=True)
    parser.add_argument("--output", default=OUT)
    parser.add_argument("--lang", choices=["ko", "ja"], default="ko")
    args = parser.parse_args(argv)
    image = compose(args.background, args.lang)
    image.save(args.output)
    print(f"{args.output}  {image.size[0]}x{image.size[1]}")


if __name__ == "__main__":
    main()
