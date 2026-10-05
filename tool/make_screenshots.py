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
MASCOT_DIR = os.path.join(ROOT, "assets", "mascot")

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
    ("detail.png", "사주로 살펴보는\n두 사람의 대화", "오행 관계를 참고한 대화 제안이에요\n실제 관계를 평가하지는 않아요"),
    ("compat.png", "생일만 알면 보는\n두 사람의 궁합", "점수가 나온 이유까지 함께 보여드려요"),
    ("invite.png", "초대코드로 친구 연결", "친구와 친구의 지도에 이름 · 사주 요약이 보여요"),
    ("home.png", "매일 아침,\n오늘의 운세를 확인하세요", "운세 기본 기능은 로그인 없이"),
    ("sub.png", "하루를 더 자세히\n살펴보는 운세", "심층 해설 · 시간대별 흐름 · 오늘의 조언"),
    ("saju.png", "내 사주 원국을\n직접 계산해드립니다", "절기 기준 네 기둥과 오행 분포"),
    ("tarot.png", "매일 새로 뽑는 타로 3장", "과거 · 현재 · 미래를 카드로 읽어보세요"),
]

# 일본어판(--lang ja). 순서·원본·마스코트는 한국어와 같다. 좁은 캡션 칸에 맞게 줄을 직접 나눈다.
SHOTS_JA = [
    ("directory.png", "登録した知り合いも\nつながった友だちも", "ご縁リストでふたりの命式をチェック"),
    ("detail.png", "四柱推命で読む\nふたりの会話のヒント", "五行の関係から会話のヒントを\n実際の関係を評価するものではありません"),
    ("compat.png", "誕生日だけでわかる\nふたりの相性", "点数の理由まで一緒にお見せします"),
    ("invite.png", "招待コードで\n友だちとつながる", "友だちのマップに名前と命式の要約が\n表示されます"),
    ("home.png", "毎朝、\n今日の運勢をチェック", "基本の運勢はログインなしで"),
    ("sub.png", "一日をもっと\nくわしく読む運勢", "くわしい解説・時間帯の流れ・\n今日のアドバイス"),
    ("saju.png", "わたしの命式を\nその場で計算", "節気にもとづく四柱と五行のバランス"),
    ("tarot.png", "毎日引ける\nタロット3枚", "過去・現在・未来をカードで読む"),
]

# 일본어 글꼴. Pretendard에는 가나가 없어 호스트(macOS)의 히라기노를 쓴다(저장소에 넣지 않는다).
FONT_JA_BOLD = "/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc"
FONT_JA_REG = "/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc"

# 캡션 왼쪽에 서서 화면을 소개하는 안내 마스코트(앱과 같은 그림). 화면마다 앱에서
# 맡은 사람이 나온다 — 인연·궁합·초대는 연이, 운세·사주·타로는 다온. 앱 화면 안에
# 같은 마스코트가 보이면 다른 포즈를 고른다.
MASCOTS = {
    "directory.png": "yeoni_heart",
    "detail.png": "yeoni_letter",
    "compat.png": "yeoni_challenge",
    "invite.png": "yeoni_sendoff",
    "home.png": "daon_wave",
    "sub.png": "daon_thinking",
    "saju.png": "daon_scroll",
    "tarot.png": "daon_celebrate",
}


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


# 캡션 마스코트의 높이와 왼쪽 여백. 글은 그 오른쪽에 왼쪽 정렬로 놓는다.
MASCOT_H = 280
MARGIN = 56
TITLE_SIZE = 58
SUB_SIZE = 32
TITLE_LINE = 72
SUB_LINE = 44


def mascot_image(name):
    with Image.open(os.path.join(MASCOT_DIR, f"{name}.webp")) as source:
        image = source.convert("RGBA")
    image = image.crop(image.getbbox())
    width = round(image.width * MASCOT_H / image.height)
    return image.resize((width, MASCOT_H), Image.LANCZOS)


def text_left(mascot):
    """글이 시작하는 x. 마스코트가 없으면 쓰지 않는다(가운데 정렬)."""
    return MARGIN + mascot.width + 40


def wrap_ja(text):
    """일본어는 띄어쓰기가 없어 어절로 못 나눈다. 줄은 원고의 \\n으로만 나눈다."""
    return text.split("\n")


def compose(src_path, title, subtitle, *, mascot=None, crop_top=CROP_TOP, crop_bottom=CROP_BOTTOM, lang="ko"):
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

    if mascot is None:
        f_title = ImageFont.truetype(FONT_BOLD, 62)
        f_sub = ImageFont.truetype(FONT_REG, 34)
        lines = wrap(d, title, f_title, W - 140)
        y = 96
        for line in lines:
            d.text((W // 2, y), line, font=f_title, fill=TEXT, anchor="ma")
            y += 78
        d.text((W // 2, y + 14), subtitle, font=f_sub, fill=DIM, anchor="ma")
        # 골드 구분선 — 캡션과 화면을 시각적으로 분리한다
        d.line([(W // 2 - 44, CAP_H - 44), (W // 2 + 44, CAP_H - 44)], fill=GOLD, width=4)
    else:
        # 마스코트가 화면 바로 위에 서서 옆의 글을 말해 주는 구도.
        figure = mascot_image(mascot)
        bottom = CAP_H - 24
        canvas.paste(figure, (MARGIN, bottom - figure.height), figure)
        x = text_left(figure)
        max_w = W - x - MARGIN
        if lang == "ja":
            f_title = ImageFont.truetype(FONT_JA_BOLD, TITLE_SIZE - 4)
            f_sub = ImageFont.truetype(FONT_JA_REG, SUB_SIZE - 2)
            lines = wrap_ja(title)
            subs = wrap_ja(subtitle)
        else:
            f_title = ImageFont.truetype(FONT_BOLD, TITLE_SIZE)
            f_sub = ImageFont.truetype(FONT_REG, SUB_SIZE)
            lines = wrap(d, title, f_title, max_w)
            subs = wrap(d, subtitle, f_sub, max_w)
        block = len(lines) * TITLE_LINE + 18 + len(subs) * SUB_LINE
        # 글 덩어리의 가운데를 마스코트의 가운데에 맞춘다.
        y = bottom - figure.height // 2 - block // 2 - 10
        for line in lines:
            d.text((x, y), line, font=f_title, fill=TEXT)
            y += TITLE_LINE
        y += 18
        for line in subs:
            d.text((x, y), line, font=f_sub, fill=DIM)
            y += SUB_LINE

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
    parser.add_argument("--lang", choices=["ko", "ja"], default="ko")
    args = parser.parse_args(argv)
    if args.crop_top < 0 or args.crop_bottom < 0:
        parser.error("crop bars must be nonnegative")

    shots = SHOTS_JA if args.lang == "ja" else SHOTS
    paths = [os.path.join(args.source_dir, name) for name, _, _ in shots]
    missing = [path for path in paths if not os.path.isfile(path)]
    if missing:
        raise FileNotFoundError("Missing required screenshots: " + ", ".join(missing))

    # Validate and render the whole set before any output writes. Save failures
    # (for example, a full disk) are not atomic.
    images = [
        compose(
            path,
            title,
            sub,
            mascot=MASCOTS.get(name),
            crop_top=args.crop_top,
            crop_bottom=args.crop_bottom,
            **({"lang": "ja"} if args.lang == "ja" else {}),
        )
        for path, (name, title, sub) in zip(paths, shots)
    ]
    os.makedirs(args.output_dir, exist_ok=True)
    for i, (img, (name, _, _)) in enumerate(zip(images, shots), start=1):
        out = os.path.join(args.output_dir, f"{i:02d}.png")
        img.save(out)
        print(f"{i:02d}.png  {img.size[0]}x{img.size[1]}  ← {name}")

    print("\n출력:", os.path.abspath(args.output_dir))


if __name__ == "__main__":
    main()
