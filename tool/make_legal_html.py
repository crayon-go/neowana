#!/usr/bin/env python3
"""lib/data/content/legal_text.dart의 본문으로 docs/*.html을 생성한다.

일본어판은 lib/data/content/ja/legal_text_ja.dart → docs/ja/*.html.

Play Console은 "웹에 공개된 URL"을 요구하므로 HTML이 따로 필요하다.
손으로 두 벌 관리하면 반드시 어긋나므로 Dart 파일을 유일한 원본으로 삼고
여기서 뽑아낸다. 문구를 고칠 곳은 항상 Dart 파일 쪽이다.

실행: python3 tool/make_legal_html.py
"""

import html
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), "..")
SRC = os.path.join(ROOT, "lib", "data", "content", "legal_text.dart")
SRC_JA = os.path.join(ROOT, "lib", "data", "content", "ja", "legal_text_ja.dart")
DOCS = os.path.join(ROOT, "docs")
DOCS_JA = os.path.join(DOCS, "ja")

TEMPLATE = """<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} | 너와 나의 운세</title>
<style>
  :root {{ color-scheme: light; }}
  body {{
    margin: 0 auto; padding: 40px 20px 80px; max-width: 720px;
    font-family: -apple-system, BlinkMacSystemFont, "Apple SD Gothic Neo",
                 "Malgun Gothic", sans-serif;
    line-height: 1.75; color: #1f2024; background: #fff;
    word-break: keep-all;
  }}
  header {{ border-bottom: 2px solid #12132B; padding-bottom: 20px; margin-bottom: 8px; }}
  h1 {{ font-size: 26px; margin: 0 0 6px; color: #12132B; }}
  .app {{ font-size: 14px; color: #6b6c75; margin: 0; }}
  h2 {{ font-size: 17px; margin: 40px 0 10px; color: #12132B; }}
  p {{ margin: 0; white-space: pre-wrap; color: #33343c; }}
  footer {{ margin-top: 56px; padding-top: 20px; border-top: 1px solid #e5e5ea;
            font-size: 13px; color: #8a8b93; }}
  a {{ color: #7a5c25; overflow-wrap: anywhere; }}
</style>
</head>
<body>
<header>
  <h1>{title}</h1>
  <p class="app">너와 나의 운세 (Neowana)</p>
</header>
{body}
<footer>최종 개정일: {revised}</footer>
<nav aria-label="법적 안내">
  <a href="privacy.html">개인정보처리방침</a> ·
  <a href="terms.html">이용약관</a> ·
  <a href="account-deletion.html">계정 삭제 요청</a> ·
  <a href="ja/{filename}" lang="ja">日本語</a>
</nav>
</body>
</html>
"""

# 일본어판. 일본어 앱 이름은 아직 정하지 않아 머리글에는 영문 표기만 쓴다.
# 일본어는 띄어쓰기가 없어 keep-all을 쓰면 줄이 넘치므로 금칙 처리(line-break)로 바꾼다.
TEMPLATE_JA = """<!DOCTYPE html>
<html lang="ja">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} | あなたとわたしの運勢</title>
<style>
  :root {{ color-scheme: light; }}
  body {{
    margin: 0 auto; padding: 40px 20px 80px; max-width: 720px;
    font-family: -apple-system, BlinkMacSystemFont, "Hiragino Sans",
                 "Hiragino Kaku Gothic ProN", "Yu Gothic", Meiryo, sans-serif;
    line-height: 1.8; color: #1f2024; background: #fff;
    line-break: strict; overflow-wrap: anywhere;
  }}
  header {{ border-bottom: 2px solid #12132B; padding-bottom: 20px; margin-bottom: 8px; }}
  h1 {{ font-size: 26px; margin: 0 0 6px; color: #12132B; }}
  .app {{ font-size: 14px; color: #6b6c75; margin: 0; }}
  h2 {{ font-size: 17px; margin: 40px 0 10px; color: #12132B; }}
  p {{ margin: 0; white-space: pre-wrap; color: #33343c; }}
  footer {{ margin-top: 56px; padding-top: 20px; border-top: 1px solid #e5e5ea;
            font-size: 13px; color: #8a8b93; }}
  a {{ color: #7a5c25; overflow-wrap: anywhere; }}
</style>
</head>
<body>
<header>
  <h1>{title}</h1>
  <p class="app">あなたとわたしの運勢 (Neowana)</p>
</header>
{body}
<footer>最終改定日：{revised}</footer>
<nav aria-label="法的なご案内">
  <a href="privacy.html">プライバシーポリシー</a> ・
  <a href="terms.html">利用規約</a> ・
  <a href="account-deletion.html">アカウント削除の依頼</a>
  ・ <a href="../{filename}">韓国語</a>
</nav>
</body>
</html>
"""

# URL 텍스트를 클릭 가능한 링크로 바꾼다. 일본어 본문은 URL 바로 뒤에 「）」「。」가
# 붙으므로 전각 괄호·문장부호에서도 끊는다(한국어 본문의 URL에는 영향 없음).
URL_RE = re.compile(r"https?://[^\s()（）「」、。]+")


def read_dart(path=SRC):
    with open(path, encoding="utf-8") as f:
        return f.read()


def resolve_consts(src):
    """Dart의 const 문자열 보간(${'$'}var)을 실제 값으로 치환하기 위해 상수를 읽는다."""
    consts = {}
    for name in ("legalRevisedAt", "legalRevisedAtJa", "appDisplayName", "contactEmail"):
        m = re.search(rf"const {name} = '([^']*)'", src)
        if m:
            consts[name] = m.group(1)
    return consts


def parse_sections(src, list_name, consts):
    """const xxxSections = <LegalSection>[ ... ]; 블록에서 (제목, 본문)을 뽑는다.

    본문에 괄호가 들어 있어서(URL, "(EEA)" 등) LegalSection(...) 전체를
    정규식으로 잡으려 하면 닫는 괄호를 잘못 물어 조항이 통째로 비어버린다.
    그래서 괄호는 보지 않고, LegalSection 단위로 자른 뒤 그 안의 문자열
    리터럴만 순서대로 긁는다. 첫 리터럴이 제목, 나머지를 이어 붙이면 본문이다.
    """
    start = src.index(f"const {list_name} = <LegalSection>[")
    depth = 0
    block = src[start:]
    for i in range(start, len(src)):
        if src[i] == "[":
            depth += 1
        elif src[i] == "]":
            depth -= 1
            if depth == 0:
                block = src[start : i + 1]
                break

    sections = []
    chunks = block.split("LegalSection(")[1:]
    for chunk in chunks:
        literals = re.findall(r"'((?:[^'\\]|\\.)*)'", chunk, re.S)
        if len(literals) < 2:
            continue
        sections.append((
            unescape(literals[0], consts),
            unescape("".join(literals[1:]), consts),
        ))
    return sections


# Dart 문자열 보간: ${name} 또는 $name
INTERP_RE = re.compile(r"\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))")


def unescape(s, consts):
    """Dart 리터럴의 이스케이프와 상수 보간을 실제 값으로 되돌린다.

    소스 정렬용 줄바꿈·들여쓰기는 리터럴 밖에 있으므로 여기 들어오지 않는다.
    즉 남아 있는 줄바꿈은 의도한 \\n 뿐이다.
    """
    s = s.replace("\\n", "\n").replace("\\'", "'").replace("\\\\", "\\")
    # Dart 식별자는 ASCII뿐이라 '$contactEmail로'·'$contactEmailに'도 이름에서 끊긴다.
    # 이름 전체로 찾아야 legalRevisedAt이 legalRevisedAtJa의 앞부분을 먹지 않는다.
    def sub(m):
        name = m.group(1) or m.group(2)
        return consts.get(name, m.group(0))

    s = INTERP_RE.sub(sub, s)
    return s.strip()



def to_html(sections, title, revised, contact_email, template=TEMPLATE, filename=""):
    chunks = []
    email = html.escape(contact_email)
    links = re.compile(f"{URL_RE.pattern}|{re.escape(email)}")
    for heading, body in sections:
        safe = html.escape(body)
        safe = links.sub(
            lambda m: f'<a href="{"mailto:" if m.group(0) == email else ""}{m.group(0)}">{m.group(0)}</a>',
            safe,
        )
        chunks.append(f"<h2>{html.escape(heading)}</h2>\n<p>{safe}</p>")
    return template.format(
        title=title, body="\n".join(chunks), revised=revised, filename=filename
    )


def write_pages(src, consts, out_dir, revised, template, pages):
    """pages: (Dart 목록 이름, 제목, 파일 이름). 삭제 안내에는 방침 11조·6조를 붙인다."""
    os.makedirs(out_dir, exist_ok=True)
    privacy_name = pages[0][0]
    for list_name, title, filename in pages:
        sections = parse_sections(src, list_name, consts)
        if filename == "account-deletion.html":
            privacy = parse_sections(src, privacy_name, consts)
            for prefix in ("11. ", "6. "):
                matched = [section for section in privacy if section[0].startswith(prefix)]
                if len(matched) != 1:
                    raise ValueError(f"삭제 안내에 필요한 방침 조항을 확인하세요: {prefix}")
                sections.extend(matched)
        path = os.path.join(out_dir, filename)
        with open(path, "w", encoding="utf-8") as f:
            f.write(to_html(sections, title, revised, consts["contactEmail"], template, filename))
        print(f"{os.path.relpath(path, DOCS)}: {len(sections)}개 조항")


def main():
    src = read_dart()
    src_ja = read_dart(SRC_JA)
    # 일본어 파일은 contactEmail을 한국어 파일에서 가져다 쓴다.
    consts = {**resolve_consts(src), **resolve_consts(src_ja)}

    write_pages(src, consts, DOCS, consts.get("legalRevisedAt", ""), TEMPLATE, [
        ("_privacySectionsKo", "개인정보처리방침", "privacy.html"),
        ("_termsSectionsKo", "이용약관", "terms.html"),
        ("_accountDeletionSectionsKo", "계정 및 데이터 삭제 요청", "account-deletion.html"),
    ])
    write_pages(src_ja, consts, DOCS_JA, consts["legalRevisedAtJa"], TEMPLATE_JA, [
        ("privacySectionsJa", "プライバシーポリシー", "privacy.html"),
        ("termsSectionsJa", "利用規約", "terms.html"),
        ("accountDeletionSectionsJa", "アカウントおよびデータの削除依頼", "account-deletion.html"),
    ])

    if "TODO" in consts.get("contactEmail", ""):
        print("\n[알림] legal_text.dart의 contactEmail이 아직 TODO입니다.")
        print("       실제 이메일로 바꾼 뒤 이 스크립트를 다시 실행하세요.")


if __name__ == "__main__":
    main()
