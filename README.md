# 너와 나의 운세

사주로 계산한 **나와 주변 사람들의 인연 지도**를 그려주는 앱.
가족·친구·동료를 초대코드로 연결하면 나를 중심으로 한 360도 지도가 생기고,
관계의 방향(귀인·조력·동료·주도·단련)은 원국이 정하되 **오늘의 역할과 거리는
일진에 따라 매일 다시 그려진다** — 이것이 매일 열어볼 이유이자 이 앱의 차별점이다.

오늘의 운세·타로·사주·기록은 로그인 없이 기기 안에서 동작하고(오프라인 가능),
인연 지도(로그인·친구 연결)만 Firebase(Auth + Firestore)를 쓴다.
Cloud Functions는 없다 — 초대·연결 검증까지 전부 보안 규칙으로 해결한다.

수익 모델은 광고(배너 · 전면 · 리워드)이며, 리워드 광고가 주 수익원이다.

---

## 📌 지금 무엇을 해야 하나

| 문서 | 내용 |
|---|---|
| **[RELEASE.md](RELEASE.md)** | **← 여기부터 읽으면 된다.** 출시까지 직접 해야 할 일 전부 (Firebase 설정은 I단계) |
| [DONE.md](DONE.md) | 이미 끝난 작업 목록 (확인용) |
| [store/listing.md](store/listing.md) | Play Console에 그대로 붙여넣을 문구와 설문 답안 |

---

## 개발 명령

`flutter`가 PATH에 없으면 먼저 RELEASE.md A단계를 실행할 것.

```bash
flutter pub get                    # 의존성 설치
flutter run                        # 에뮬레이터/기기에서 실행
flutter analyze                    # 코드 점검 (No issues found! 가 정상)
flutter test                       # 테스트 (134개 통과가 정상)
flutter build appbundle --release  # Play Store 업로드용 AAB
```

Firestore 보안 규칙 테스트 (규칙을 고쳤으면 반드시):

```bash
cd tool/rules_test && npm install && npm run test   # 에뮬레이터에서 27개 통과가 정상
```

자료 재생성:

```bash
python3 tool/make_icon.py          # 아이콘 · 스플래시 · 그래픽 이미지
python3 tool/make_legal_html.py    # docs/privacy.html, docs/terms.html
python3 tool/make_screenshots.py   # 스토어 스크린샷 (원본은 /tmp/shots)
dart run flutter_launcher_icons    # 아이콘을 각 플랫폼에 반영
dart run flutter_native_splash:create
```

---

## 구조

```
lib/
  core/       시드, 광고, 알림, 저장, 테마, 동의(EEA), Firebase 부팅, 인증
  data/       운세 엔진 + 사주/궁합/역할 엔진 + 문장 풀 + 법적 문서 원문
    remote/   Firestore 저장소 (연결 · 초대 · 연락처 · 사용자)
  screens/    온보딩 · 홈 · 상세 · 타로 · 설정 · 약관 · 로그인
    inyeon/   인연 지도 · 초대 · 관계 상세 · 친구 지도
  widgets/    점수 링, 배너 슬롯, 360도 관계도(relation_map)
tool/         아이콘 · 약관 HTML · 스크린샷 생성 + rules_test/(규칙 테스트)
docs/         호스팅용 개인정보처리방침 · 이용약관
store/        Play Console 제출 자료
firestore.rules   보안 규칙 — 데이터 모델 설명이 파일 머리말에 있다
```

### 결과가 매일 바뀌면서도 다시 들어오면 같은 이유

`lib/core/seed.dart`가 `(생년월일 | 날짜 | 카테고리)`를 해시해서 난수 시드로 쓴다.
같은 입력 → 같은 결과이므로 저장할 필요가 없고, 날짜가 바뀌면 전부 새로 나온다.
인연 지도의 역할도 같은 원리다 — `(두 사람의 사주 카드, 날짜)`의 순수 함수라
A와 B의 기기에서 항상 같은 관계가 나온다 (`lib/data/relation_role.dart`).

### 인연 지도의 프라이버시 원칙

생년월일 원본은 `users/{uid}`(본인만 접근)에만 있다. 친구에게 공유되는 것은
사주 요약 카드(일간·년지·오행 분포, `lib/data/saju_card.dart`)뿐이고,
친구의 친구 지도는 볼 수 있어도 그 너머로는 규칙이 읽기를 거부한다(1-depth).
