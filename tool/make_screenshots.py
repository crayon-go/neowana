#!/usr/bin/env python3
"""앱 화면 원본에 문구를 얹어 Play Console용 이미지를 만든다.

왜 문구를 얹는가:
스토어 방문자는 스크린샷을 1초씩 훑는다. 앱 화면만 올려두면 무슨 앱인지
모르고 지나간다. 화면마다 한 줄 설명을 붙이면 설치 전환율이 확실히 오른다.

Play Console 규격: 각 변 320~3840px, 긴 변은 짧은 변의 2배 이내.
권장 세로 규격: 9:16, 최소 1080x1920. 문구 영역은 전체 높이의 20% 이내.

실행: python3 tool/make_screenshots.py
경로 변경: --source-dir <원본 폴더> --output-dir <출력 폴더>
OS 바 없는 위젯 렌더: --crop-top 0 --crop-bottom 0
입력: /tmp/shots/<화면이름>.png (adb exec-out screencap -p 결과, SHOTS 참고)

촬영 준비 두 가지:
 1. 배너 광고가 찍히면 안 된다. BannerAdSlot 은 광고가 로드되기 전까지 자리를
    차지하지 않으므로, AdService.init() 을 부르지 않는 임시 진입점으로 실행하거나
    비행기 모드로 촬영한다.
  2. 첫 장은 인연 목록(directory.png)이다. 직접 등록한 지인과 연결한 친구가
     있는 목록 화면을 준비한다.
출력: store/screenshots/
"""

import argparse
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..")
SRC = "/tmp/shots"
OUT = os.path.join(ROOT, "store", "screenshots")
FONT_BOLD = os.path.join(ROOT, "assets", "fonts", "Pretendard-Bold.otf")
FONT_REG = os.path.join(ROOT, "assets", "fonts", "Pretendard-SemiBold.otf")

W, H = 1080, 1920
INK = (18, 19, 43)
GOLD = (227, 183, 120)
TEXT = (242, 241, 247)
DIM = (155, 155, 184)

# 캡션 영역 높이. 화면 내용이 잘리지 않도록 원본을 축소해서 아래에 넣는다.
CAP_H = 380

# (원본 파일, 큰 문구, 작은 문구)
# 순서가 곧 스토어 노출 순서다. 첫 장은 인연 목록을 둔다.
SHOTS = [
    ("directory.png", "등록한 지인과 연결한 친구를\n한 목록에서", "인연 목록에서 두 사람의 사주 해석을 살펴보세요"),
    ("detail.png", "사주로 살펴보는\n두 사람의 대화", "오행 관계를 참고한 제안 · 실제 관계 평가는 아니에요"),
    ("invite.png", "초대코드로 친구 연결", "친구와 친구의 지도에 이름 · 사주 요약이 보여요"),
    ("home.png", "매일 아침,\n오늘의 운세를 확인하세요", "운세 기본 기능은 로그인 없이"),
    ("sub.png", "하루를 더 자세히\n살펴보는 운세", "심층 해설 · 시간대별 흐름 · 오늘의 조언"),
    ("saju.png", "내 사주 원국을\n직접 계산해드립니다", "절기 기준 네 기둥과 오행 분포"),
    ("tarot.png", "매일 새로 뽑는 타로 3장", "과거 · 현재 · 미래를 카드로 읽어보세요"),
    ("record.png", "하루를 돌아보며\n직접 기록해보세요", "내가 남긴 운세 자기평가와 한 줄 기록"),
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


# 실제 OS 바가 포함된 원본에만 적용한다. 위젯 렌더는 0/0을 지정한다.
CROP_TOP = 105
CROP_BOTTOM = 60


def compose(src_path, title, subtitle, *, crop_top=CROP_TOP, crop_bottom=CROP_BOTTOM):
    if crop_top < 0 or crop_bottom < 0:
        raise ValueError("crop bars must be nonnegative")
    with Image.open(src_path) as source:
        if source.height <= crop_top + crop_bottom:
            raise ValueError(
                f"{src_path}: source height {source.height} must exceed "
                f"crop bars ({crop_top + crop_bottom}px)"
            )
        shot = source.convert("RGB")
    shot = shot.crop((0, crop_top, shot.width, shot.height - crop_bottom))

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

    # 앱 화면: 너비와 남은 높이 안에 전체 내용을 맞추고 가로 가운데 정렬
    avail_h = H - CAP_H
    scale = min(W / shot.width, avail_h / shot.height)
    new_w = max(1, int(shot.width * scale))
    new_h = max(1, int(shot.height * scale))
    resized = shot.resize((new_w, new_h), Image.LANCZOS)
    canvas.paste(resized, ((W - new_w) // 2, CAP_H))

    return canvas


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-dir", default=SRC)
    parser.add_argument("--output-dir", default=OUT)
    parser.add_argument("--crop-top", type=int, default=CROP_TOP)
    parser.add_argument("--crop-bottom", type=int, default=CROP_BOTTOM)
    args = parser.parse_args(argv)
    if args.crop_top < 0 or args.crop_bottom < 0:
        parser.error("crop bars must be nonnegative")

    paths = [os.path.join(args.source_dir, name) for name, _, _ in SHOTS]
    missing = [path for path in paths if not os.path.isfile(path)]
    if missing:
        raise FileNotFoundError("Missing required screenshots: " + ", ".join(missing))

    # Validate and render the whole set before any output writes. Save failures
    # (for example, a full disk) are not atomic.
    images = [
        compose(path, title, sub, crop_top=args.crop_top, crop_bottom=args.crop_bottom)
        for path, (_, title, sub) in zip(paths, SHOTS)
    ]
    os.makedirs(args.output_dir, exist_ok=True)
    for i, (img, (name, _, _)) in enumerate(zip(images, SHOTS), start=1):
        out = os.path.join(args.output_dir, f"{i:02d}.png")
        img.save(out)
        print(f"{i:02d}.png  {img.size[0]}x{img.size[1]}  ← {name}")

    print("\n출력:", os.path.abspath(args.output_dir))


if __name__ == "__main__":
    main()
