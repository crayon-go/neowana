#!/usr/bin/env python3
"""에뮬레이터 원본 스크린샷에 문구를 얹어 Play Console용 이미지를 만든다.

왜 문구를 얹는가:
스토어 방문자는 스크린샷을 1초씩 훑는다. 앱 화면만 올려두면 무슨 앱인지
모르고 지나간다. 화면마다 한 줄 설명을 붙이면 설치 전환율이 확실히 오른다.

Play Console 규격: 각 변 320~3840px, 비율 2:1 이내. 1080x2400은 통과한다.

실행: python3 tool/make_screenshots.py
입력: /tmp/shots/<화면이름>.png (adb exec-out screencap -p 결과, SHOTS 참고)

촬영 준비 두 가지:
 1. 배너 광고가 찍히면 안 된다. BannerAdSlot 은 광고가 로드되기 전까지 자리를
    차지하지 않으므로, AdService.init() 을 부르지 않는 임시 진입점으로 실행하거나
    비행기 모드로 촬영한다.
 2. 인연 지도는 지인이 여러 명이어야 지도처럼 보인다. 생년월일을 2일 간격으로
    주면 일간 오행이 다섯 종류가 되어 5개 섹터가 모두 채워진다.
출력: store/screenshots/
"""

import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..")
SRC = "/tmp/shots"
OUT = os.path.join(ROOT, "store", "screenshots")
FONT_BOLD = os.path.join(ROOT, "assets", "fonts", "Pretendard-Bold.otf")
FONT_REG = os.path.join(ROOT, "assets", "fonts", "Pretendard-SemiBold.otf")

W, H = 1080, 2400
INK = (18, 19, 43)
GOLD = (227, 183, 120)
TEXT = (242, 241, 247)
DIM = (155, 155, 184)

# 캡션 영역 높이. 화면 내용이 잘리지 않도록 원본을 축소해서 아래에 넣는다.
CAP_H = 380

# (원본 파일, 큰 문구, 작은 문구)
# 순서가 곧 스토어 노출 순서다. 첫 장은 이 앱만 가진 것 — 인연 지도를 둔다.
# 운세·타로·사주는 경쟁 앱에도 있으니 뒤로 보낸다.
SHOTS = [
    ("map.png", "매일 새로 그려지는\n나의 인연 지도", "가족 · 친구 · 동료와의 관계를 사주로 계산합니다"),
    ("detail.png", "오늘 이 사람과 나는\n어떤 사이일까요", "점수만 주지 않고 왜 그런지 근거까지"),
    ("invite.png", "초대코드 하나로 연결", "이름과 사주 요약만 공유 · 생년월일은 비공개"),
    ("home.png", "매일 아침,\n오늘의 운세를 확인하세요", "생년월일만 입력하면 끝 · 회원가입 없음"),
    ("sub.png", "총운부터 애정·금전·직장·건강까지", "행운의 색 · 숫자 · 방향도 함께"),
    ("saju.png", "내 사주 원국을\n직접 계산해드립니다", "절기 기준 네 기둥과 오행 분포"),
    ("tarot.png", "매일 새로 뽑는 타로 3장", "과거 · 현재 · 미래를 카드로 읽어보세요"),
    ("record.png", "어제 운세가 맞았는지\n기록해보세요", "나만의 적중률과 한 줄 기록이 쌓입니다"),
]


def wrap(draw, text, font, max_w):
    """한글은 어절 단위로 줄바꿈해야 읽기 좋다."""
    lines = []
    for para in text.split("\n"):
        line = ""
        for word in para.split(" "):
            trial = f"{line} {word}".strip()
            if draw.textlength(trial, font=font) <= max_w or not line:
                line = trial
            else:
                lines.append(line)
                line = word
        lines.append(line)
    return lines


# 에뮬레이터의 상태바(시각·와이파이 아이콘)와 하단 제스처 바를 잘라낸다.
# 남겨두면 "에뮬레이터에서 찍은 티"가 나서 완성도가 떨어져 보인다.
CROP_TOP = 105
CROP_BOTTOM = 60


def compose(src_path, title, subtitle):
    shot = Image.open(src_path).convert("RGB")
    shot = shot.crop((0, CROP_TOP, shot.width, shot.height - CROP_BOTTOM))

    canvas = Image.new("RGB", (W, H), INK)
    d = ImageDraw.Draw(canvas)

    f_title = ImageFont.truetype(FONT_BOLD, 62)
    f_sub = ImageFont.truetype(FONT_REG, 34)

    # 캡션
    lines = wrap(d, title, f_title, W - 140)
    y = 96
    for line in lines:
        d.text((W // 2, y), line, font=f_title, fill=TEXT, anchor="ma")
        y += 78
    d.text((W // 2, y + 14), subtitle, font=f_sub, fill=DIM, anchor="ma")

    # 골드 구분선 — 캡션과 화면을 시각적으로 분리한다
    d.line([(W // 2 - 44, CAP_H - 44), (W // 2 + 44, CAP_H - 44)], fill=GOLD, width=4)

    # 앱 화면 — 남은 높이에 맞춰 축소하고 가로 가운데 정렬
    avail_h = H - CAP_H
    scale = avail_h / shot.height
    new_w = int(shot.width * scale)
    resized = shot.resize((new_w, avail_h), Image.LANCZOS)
    canvas.paste(resized, ((W - new_w) // 2, CAP_H))

    return canvas


def main():
    os.makedirs(OUT, exist_ok=True)
    missing = []
    for i, (name, title, sub) in enumerate(SHOTS, start=1):
        path = os.path.join(SRC, name)
        if not os.path.exists(path):
            missing.append(name)
            continue
        img = compose(path, title, sub)
        out = os.path.join(OUT, f"{i:02d}.png")
        img.save(out)
        print(f"{i:02d}.png  {img.size[0]}x{img.size[1]}  ← {name}")

    if missing:
        print("\n원본 없음:", ", ".join(missing))
    print("\n출력:", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
