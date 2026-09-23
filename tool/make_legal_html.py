#!/usr/bin/env python3
"""lib/data/content/legal_text.dart의 본문으로 docs/*.html을 생성한다.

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
DOCS = os.path.join(ROOT, "docs")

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
  <a href="account-deletion.html">계정 삭제 요청</a>
</nav>
</body>
</html>
"""

# URL 텍스트를 클릭 가능한 링크로 바꾼다
URL_RE = re.compile(r"https?://[^\s()]+")


def read_dart():
    with open(SRC, encoding="utf-8") as f:
        return f.read()


def resolve_consts(src):
    """Dart의 const 문자열 보간(${'$'}var)을 실제 값으로 치환하기 위해 상수를 읽는다."""
    consts = {}
    for name in ("legalRevisedAt", "appDisplayName", "contactEmail"):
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


def unescape(s, consts):
    """Dart 리터럴의 이스케이프와 상수 보간을 실제 값으로 되돌린다.

    소스 정렬용 줄바꿈·들여쓰기는 리터럴 밖에 있으므로 여기 들어오지 않는다.
    즉 남아 있는 줄바꿈은 의도한 \\n 뿐이다.
    """
    s = s.replace("\\n", "\n").replace("\\'", "'").replace("\\\\", "\\")
    for name, value in consts.items():
        s = s.replace("${" + name + "}", value).replace("$" + name, value)
    return s.strip()


def to_html(sections, title, revised, contact_email):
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
    return TEMPLATE.format(title=title, body="\n".join(chunks), revised=revised)


def main():
    src = read_dart()
    consts = resolve_consts(src)
    revised = consts.get("legalRevisedAt", "")
    os.makedirs(DOCS, exist_ok=True)

    for list_name, title, filename in [
        ("privacySections", "개인정보처리방침", "privacy.html"),
        ("termsSections", "이용약관", "terms.html"),
        ("accountDeletionSections", "계정 및 데이터 삭제 요청", "account-deletion.html"),
    ]:
        sections = parse_sections(src, list_name, consts)
        if filename == "account-deletion.html":
            privacy = parse_sections(src, "privacySections", consts)
            for prefix in ("11. ", "6. "):
                matched = [section for section in privacy if section[0].startswith(prefix)]
                if len(matched) != 1:
                    raise ValueError(f"삭제 안내에 필요한 방침 조항을 확인하세요: {prefix}")
                sections.extend(matched)
        path = os.path.join(DOCS, filename)
        with open(path, "w", encoding="utf-8") as f:
            f.write(to_html(sections, title, revised, consts["contactEmail"]))
        print(f"{filename}: {len(sections)}개 조항")

    if "TODO" in consts.get("contactEmail", ""):
        print("\n[알림] legal_text.dart의 contactEmail이 아직 TODO입니다.")
        print("       실제 이메일로 바꾼 뒤 이 스크립트를 다시 실행하세요.")


if __name__ == "__main__":
    main()
