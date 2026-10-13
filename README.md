# 너와 나의 운세

사주로 계산한 **나와 주변 사람들의 인연 지도**를 그려주는 앱.
가족·친구·동료를 초대코드로 연결하거나 직접 입력해 목록에서 관리한다.
정적 보조 지도와 관계 해설을 제공하며, 오늘의 관계 역할은 일진을 반영한다.

오늘의 운세·타로·사주·기록은 로그인 없이 기기 안에서 동작하고(오프라인 가능),
로그인·친구 연결은 Firebase(Auth + Firestore)를 쓴다.
계정 삭제는 Cloud Functions의 서버 작업으로 처리하도록 구현되어 있다.
새 규칙·Functions·클라이언트는 함께 검증해야 하며, 로컬 구현 완료가 운영 배포 완료를 뜻하지 않는다.

수익 모델은 광고(배너 · 전면 · 리워드)이며, 리워드 광고가 주 수익원이다.

---

## 📌 지금 무엇을 해야 하나

| 문서 | 내용 |
|---|---|
| **[수정 릴리스 AAB 1.0.0+14](docs/RELEASE_AAB_1.0.0_14.md)** | 서명 AAB·해시·한국어/일본어 출시 노트, 업로드 전 상태 |
| **[2026-10-14 출시 준비 상태](docs/RELEASE_READINESS_2026-10-14.md)** | 확인한 배포 기록, 전용 규칙 검사, 기기 검증 보류와 다음 순서 |
| **[2026-10-13 제품·사용 흐름 검토](docs/PRODUCT_REVIEW_2026-10-13.md)** | 1.0.0+13 소스의 홈·입력·공유·초대 개선, 최신 로컬 검사와 남은 확인 |
| [12단계 판정·인수인계](docs/AUDIT_STAGE12.md) | 이전 감사 시점의 출시 보류 사유와 해소 순서 |
| [이전 릴리스 AAB 1.0.0+3](docs/RELEASE_AAB_1.0.0_3.md) | 해당 버전의 서명 산출물·해시·검증 기록 |
| [보류한 실기기 검증](docs/DEFERRED_CHECKS.md) | 사용자 요청 시 다시 안내할 Android 휴대폰 검증 목록 |
| [Firebase 운영 반영 결과](docs/DEPLOYMENT_2026-09-22.md) | 보강 규칙·삭제 서버·TTL 배포 상태와 남은 실기기/알림 검증 |
| [실제 삭제 서버 검증](docs/PRODUCTION_E2E_2026-09-22.md) | 전용 시험 계정 정리·재생성 차단과 Android 에뮬레이터 업데이트 결과 |
| **[개발·배포 준비](docs/DEVELOPMENT.md)** | 현재 도구 버전, 안전한 검증, 커밋 전 로컬 검사 및 출시 차단 조건 |
| [서버 계정 삭제](docs/ACCOUNT_DELETION.md) | 규칙·Functions·클라이언트의 동시 출시 조건과 운영 절차 |
| [RELEASE.md](RELEASE.md) | 과거 출시 작업 안내. 완료 표시는 현재 상태를 재확인해야 함 |
| [DONE.md](DONE.md) | 과거 작업 이력. 단계별 감사 문서와 대조할 것 |
| [store/listing.md](store/listing.md) | 배포 빌드·정책 대조 및 승인 후 제출할 스토어 초안 |

---

## 개발 명령

검증 기준은 Flutter 3.47.0 / Dart 3.13.0이다. 최소 버전과 준비 절차는 개발 문서를 참고한다.
일반 `flutter run`은 운영 Firebase 설정을 사용하므로 격리 테스트 명령이 아니다.

```bash
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub  # 서명 비밀 없이 컴파일 검증, 배포용 아님
```

Firestore 보안 규칙 테스트 (규칙을 고쳤으면 반드시):

```bash
npm ci --ignore-scripts --prefix tool/rules_test
npm --prefix tool/rules_test test  # Java 21, firebase-tools 15.28.2 필요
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
functions/    서버 계정 삭제 작업 · 재시도 · 검증
store/        Play Console 제출 자료
firestore.rules   보안 규칙 — 데이터 모델 설명이 파일 머리말에 있다
```

### 결과가 매일 바뀌면서도 다시 들어오면 같은 이유

`lib/core/seed.dart`가 `(생년월일 | 날짜 | 카테고리)`를 해시해서 난수 시드로 쓴다.
같은 입력 → 같은 결과이므로 저장할 필요가 없고, 날짜가 바뀌면 전부 새로 나온다.
인연 지도의 역할도 같은 원리다 — `(두 사람의 사주 카드, 날짜)`의 순수 함수라
A와 B의 기기에서 항상 같은 관계가 나온다 (`lib/data/relation_role.dart`).

### 인연 지도의 프라이버시 원칙

내 프로필의 생년월일 원본은 `users/{uid}`(본인만 접근)에 있다. 친구에게 공유되는 것은
사주 요약 카드(일간·년지·오행 분포, `lib/data/saju_card.dart`)뿐이고,
친구의 친구 지도는 볼 수 있어도 그 너머로는 규칙이 읽기를 거부한다(1-depth).
