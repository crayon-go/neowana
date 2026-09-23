#!/usr/bin/env python3
"""앱 아이콘 / 스플래시 / 스토어 그래픽 생성.

디자인 근거:
- 앱 테마(딥네이비 + 골드)와 같은 색을 써서 아이콘→스플래시→앱이 이어지게 한다.
- 초승달 하나만 크게 넣는다. 스토어 목록에서 아이콘은 48px로 보이므로
  요소가 2개 이상이면 뭉개져서 아무것도 안 보인다.
- 안드로이드 어댑티브 아이콘은 원형/스퀴클로 잘리므로, 전경(foreground)은
  가운데 66% 안에만 그린다.

실행: python3 tool/make_icon.py
"""

import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "icon")
STORE = os.path.join(os.path.dirname(__file__), "..", "store")
FONT = os.path.join(os.path.dirname(__file__), "..", "assets", "fonts", "Pretendard-Bold.otf")

INK = (18, 19, 43)
INK_LIFT = (38, 41, 85)
GOLD = (227, 183, 120)
GOLD_LIGHT = (245, 214, 165)
TEXT = (242, 241, 247)


def gradient(size, top, bottom):
    """세로 그라데이션 배경."""
    w, h = size
    img = Image.new("RGB", size)
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line(
            [(0, y), (w, y)],
            fill=tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)),
        )
    return img


def crescent_mask(size, cx, cy, r, offset_ratio=0.42, shrink=0.94):
    """초승달 알파 마스크. 큰 원에서 살짝 비킨 원을 빼서 만든다."""
    ss = 4  # 안티에일리어싱용 슈퍼샘플링
    m = Image.new("L", (size * ss, size * ss), 0)
    d = ImageDraw.Draw(m)
    CX, CY, R = cx * ss, cy * ss, r * ss
    d.ellipse([CX - R, CY - R, CX + R, CY + R], fill=255)
    # 빼는 원: 오른쪽 위로 비껴 놓으면 왼쪽이 두꺼운 초승달이 된다
    ox, oy, orr = CX + R * offset_ratio, CY - R * offset_ratio * 0.55, R * shrink
    d.ellipse([ox - orr, oy - orr, ox + orr, oy + orr], fill=0)
    return m.resize((size, size), Image.LANCZOS)


def sparkle(draw, cx, cy, r, color, thin=0.30):
    """4방향 별. 다이아몬드 4개를 이어 붙인 형태."""
    w = r * thin
    draw.polygon(
        [(cx, cy - r), (cx + w, cy - w), (cx + r, cy), (cx + w, cy + w),
         (cx, cy + r), (cx - w, cy + w), (cx - r, cy), (cx - w, cy - w)],
        fill=color,
    )


def draw_moon_layer(size, scale=1.0, dy=0.0, with_sparkles=True):
    """투명 배경 위에 골드 초승달 + 별. scale은 캔버스 대비 비율."""
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cx = size * 0.5
    cy = size * (0.5 + dy)
    r = size * 0.27 * scale

    # 달 본체 — 위쪽이 밝은 그라데이션
    body = gradient((size, size), GOLD_LIGHT, GOLD).convert("RGBA")
    mask = crescent_mask(size, cx - r * 0.10, cy, r)
    layer.paste(body, (0, 0), mask)

    # 은은한 글로우 — 어두운 배경에서 아이콘이 떠 보이게 한다
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    glow.paste(Image.new("RGBA", (size, size), GOLD + (90,)), (0, 0), mask)
    glow = glow.filter(ImageFilter.GaussianBlur(size * 0.035))
    layer = Image.alpha_composite(glow, layer)

    if with_sparkles:
        d = ImageDraw.Draw(layer)
        # 반투명 골드를 네이비 위에 얹으면 탁한 카키색이 된다.
        # 알파를 낮추는 대신 색 자체를 어둡게 해서 불투명하게 찍는다.
        for fx, fy, fr, color in [
            (0.72, 0.30, 0.055, GOLD_LIGHT),
            (0.79, 0.46, 0.030, GOLD),
            (0.63, 0.20, 0.022, (188, 150, 98)),
        ]:
            sparkle(d, size * fx, size * (fy + dy), size * fr * scale,
                    color + (255,))
    return layer


def make_icons():
    os.makedirs(OUT, exist_ok=True)
    S = 1024

    # 1) 전체 아이콘 (iOS + 안드로이드 레거시)
    full = gradient((S, S), INK_LIFT, INK).convert("RGBA")
    full = Image.alpha_composite(full, draw_moon_layer(S))
    full.convert("RGB").save(os.path.join(OUT, "icon.png"))
    # Play requires a 512px, 32-bit PNG; launcher assets keep their existing format.
    os.makedirs(STORE, exist_ok=True)
    full.resize((512, 512), Image.LANCZOS).save(os.path.join(STORE, "app_icon_512.png"))

    # 2) 안드로이드 어댑티브 전경 — 가운데 66%만 사용해야 잘리지 않는다
    fg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    fg = Image.alpha_composite(fg, draw_moon_layer(S, scale=0.68))
    fg.save(os.path.join(OUT, "icon_foreground.png"))

    # 3) 스플래시 — 화면 가운데 놓이므로 여백을 더 크게 잡는다
    sp = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sp = Image.alpha_composite(sp, draw_moon_layer(S, scale=0.80))
    sp.save(os.path.join(OUT, "splash.png"))

    print("아이콘 3종 생성 완료 →", os.path.abspath(OUT))


def make_feature_graphic():
    """Play Console 그래픽 이미지 1024x500 (필수 항목)."""
    os.makedirs(STORE, exist_ok=True)
    W, H = 1024, 500
    img = gradient((W, H), INK_LIFT, INK).convert("RGBA")

    # 별은 끄고 달만 쓴다. 별 위치가 텍스트와 겹쳐서 글자가 지저분해진다.
    moon = draw_moon_layer(H, scale=0.62, with_sparkles=False)
    img.alpha_composite(moon, (int(W * 0.04), 0))

    d = ImageDraw.Draw(img)
    # 빈 오른쪽 위 공간에만 별을 따로 찍는다
    sparkle(d, W * 0.93, H * 0.18, 22, GOLD_LIGHT + (255,))
    try:
        f_title = ImageFont.truetype(FONT, 92)
        f_sub = ImageFont.truetype(FONT, 40)
    except OSError:
        f_title = f_sub = ImageFont.load_default()

    x = int(W * 0.40)
    d.text((x, H * 0.30), "너와 나의 운세", font=f_title, fill=TEXT, anchor="lm")
    d.text((x, H * 0.55), "사주로 살펴보는 나와 인연", font=f_sub, fill=GOLD, anchor="lm")
    d.text((x, H * 0.70), "오늘의 운세 · 궁합 · 타로", font=f_sub, fill=(155, 155, 184), anchor="lm")

    img.convert("RGB").save(os.path.join(STORE, "feature_graphic_1024x500.png"))
    print("그래픽 이미지 생성 완료 → store/feature_graphic_1024x500.png")


if __name__ == "__main__":
    make_icons()
    make_feature_graphic()
