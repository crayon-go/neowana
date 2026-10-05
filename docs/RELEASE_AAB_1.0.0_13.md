# Android 릴리스 AAB 준비 결과 (버전 13) — 일본어판

2026-10-05 `pubspec.yaml`을 `1.0.0+13`으로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 12 기록](RELEASE_AAB_1.0.0_12.md)을 본다(버전 12는 10/4 제출 16으로 출시됨).

**일본어 지원**(사용자 요청: 일본을 출시 국가로)
- 앱 언어 `AppLang`(ko·ja): 기기 언어가 일본어면 일본어, 설정 '언어 · 言語'에서 직접 선택. 화면 문구 1,191개(`lib/l10n/ja_ui_*.dart`)와 해설 본문 전체(`lib/data/content/ja/`) 일본어. 한국어 화면·운세 결과는 그대로.
- 일본어 앱 이름 「あなたとわたしの運勢」(아이콘 이름 `values-ja/strings.xml`, 공유 워터마크·문구).
- 태어난 나라(한국·일본): 일본 출생은 일본 표준시 그대로 시주 계산, 1948~1951 서머타임만 되돌림. 프로필 `birthCountry`는 일본일 때만 저장.
- 법률 문서 일본어판(앱 안 + `docs/ja/`), 카카오 공유 버튼은 한국어에서만.

**서버 (같은 날 배포, 사용자 승인)**
- Firestore 규칙: 프로필 `birthCountry`('KR'·'JP', 바꾸면 버전 보호), 푸시 토큰 `lang`('ko'·'ja'). 규칙 테스트 289+66 통과 후 `firebase deploy --only firestore:rules`.
- 함수 `notifyInviterOnConnection`: 토큰 문서 `lang`이 ja면 일본어 연결 알림. 함수 테스트 통과 후 이 함수만 배포.
- haru-unse-docs에 `ja/privacy.html`·`ja/terms.html`·`ja/account-deletion.html` 게시(HTTP 200 확인), 한국어 페이지에 日本語 링크.

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `7ef6c24` + 버전 변경 |
| versionName / versionCode | `1.0.0` / `13` |
| 크기 | 82,397,049 bytes, 약 82.4 MB |
| SHA-256 | `83bcaffbe8b64a5288441f3905a9d4bb79db8f6647da3f28fb2afbfb28475551` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(이전과 동일), `jarsigner` "jar verified." |

검증: `flutter test` 1,498개·`flutter analyze`·문구 검사(`tool/l10n_keys.dart --check`, 일본어 빠진 열쇠 0)·GitHub CI 통과. 에뮬레이터에서 일본어 홈·상세·사주·궁합·인연·기록·설정 확인(`generated/101_ja`).

## Play 콘솔 반영 (2026-10-05, 사용자 승인)

- 비공개 테스트 - Alpha `releases/13` 업로드, 출시 노트 ko-KR·ja-JP 두 언어. 검토 "출시 준비됨", 신규 설치 23.5MB(+184KB).
- Alpha 트랙 국가/지역에 **일본 추가**(대한민국 + 일본).
- 스토어 등록정보 번역 **일본어(ja-JP)** 추가: 앱 이름 「あなたとわたしの運勢 - 四柱推命・相性・今日の運勢」, 간단·자세한 설명(`store/ja/listing_ja.md`), 그래픽 이미지·휴대전화 스크린샷 8장(`store/ja/`, 라이브러리 이름 `ja_*`). 아이콘은 기본 그대로.
- 게시 개요 대기 3건(13 출시, 국가 일본 추가, 스토어 일본어). **제출은 사용자 몫.**
- 일본에 사는 사람 누구나 설치하려면 프로덕션 출시(10/11부터 G-5 신청·승인 후)에 한국+일본을 고른다. 그 전에는 테스터 그룹 사람만.
