# 이미 완료된 작업

출시에 필요한 작업 중 **계정·결제·호스팅을 제외한 전부**가 끝난 상태다.
남은 일은 [`RELEASE.md`](RELEASE.md)에만 정리돼 있다. 이 문서는 확인용이다.

현재 상태:

```
flutter analyze   → No issues found!
flutter test      → 137개 전부 통과
Firestore 규칙 테스트 → 30개 전부 통과 (에뮬레이터) + 프로덕션 배포됨
flutter build apk --debug → 성공
```

---

## 인연 지도 피벗 (2026-08-29 완료)

앱이 '하루운세' → **'너와 나의 운세'**(`com.mintchoco.neowana`)로 피벗됐다.
코드·규칙·문서·테스트 전부 완료. **Firebase 설정도 끝나서 실제 서버로 동작한다**
(프로젝트 `neowana-2b09b`, 규칙 프로덕션 배포, SHA 4개 등록, 계정 2개로 E2E 확인).

| 작업 | 파일 |
|---|---|
| 리네임 (앱명·패키지·번들ID·문서) | 전체 ~20곳 |
| Firebase 부트스트랩 (실패해도 앱 동작) | `lib/core/firebase_boot.dart`, `lib/firebase_options.dart`(자리표시자) |
| 로그인 (Google·Apple·이메일 / 카카오 OIDC는 플래그) | `lib/core/auth_service.dart`, `lib/screens/login_screen.dart` |
| 데이터 모델 + 보안 규칙 (1-depth, Functions 없음) | `firestore.rules`, `lib/data/remote/*.dart` |
| 규칙 테스트 30개 | `tool/rules_test/` |
| 사주 요약 카드 (생년월일 비공개 장치) | `lib/data/saju_card.dart` |
| 궁합 점수 코어 추출 (기존 출력과 동일 보장) | `lib/data/compatibility.dart` `compatScoreOf` |
| 일일 역할 엔진 (섹터 불변 · 역할 매일 변화) | `lib/data/relation_role.dart`, `lib/data/content/relation_text.dart` |
| 360도 관계도 위젯 (좌우 섹터 제목이 화면 밖으로 잘리던 것 2026-08-30 수정) | `lib/widgets/relation_map.dart` |
| 하단 3탭 (오늘·인연·기록) | `lib/screens/root_shell.dart` |
| 인연 탭 (지도·초대·수동 등록·관계 상세·친구 지도) | `lib/screens/inyeon/*.dart` |
| 계정 섹션 (로그아웃·계정 삭제) | `lib/screens/settings_screen.dart` |
| 개인정보처리방침·약관 전면 개정 + HTML 재생성 | `lib/data/content/legal_text.dart`, `docs/*.html` |
| 스토어 문구·데이터 세이프티 답안 갱신 | `store/listing.md` |
| 신규 테스트 18개 (카드·역할·지도 위젯) | `test/saju_card_test.dart`, `test/relation_role_test.dart`, `test/relation_map_widget_test.dart` |

---

## 앱 기능 (전부 동작 확인됨)

| 화면 | 파일 | 내용 |
|---|---|---|
| 온보딩 | `lib/screens/onboarding_screen.dart` | 생년월일 입력, 태어난 시진 선택 |
| 홈 | `lib/screens/home_screen.dart` | 총운 점수, 4개 카테고리, 행운 정보, 연속 접속 |
| 상세 | `lib/screens/detail_screen.dart` | 리워드 광고로 열리는 심층 해설 |
| 타로 | `lib/screens/tarot_screen.dart` | 3장 뽑기 + 정/역방향 해석, 1일 1회 |
| 내 운세 기록 | `lib/screens/record_screen.dart` | 적중 피드백 3버튼, 한 줄 기록(일기), 적중률·평균 총운 |
| 내 사주 원국 | `lib/screens/saju_screen.dart` | 연·월·일·시 네 기둥 + 오행 분포 |
| 궁합 보기 | `lib/screens/compat_screen.dart` | 점수 + 근거 4항목, 이미지로 공유, 최근 상대 5명 |
| 설정 | `lib/screens/settings_screen.dart` | 생년월일·알림 변경, 약관 보기 |
| 약관 | `lib/screens/legal_screen.dart` | 앱 안에서 바로 열림 (오프라인 동작) |

- 운세는 **생년월일 + 태어난 시진 + 날짜 + 카테고리를 해시한 시드**로 만든다.
  서버가 없으니 운영비가 0원이고, 인터넷 없이도 동작한다.
- 같은 날 다시 들어와도 **같은 결과**가 나온다. 자정이 지나면 새로 바뀐다.
  앱을 켜둔 채 날이 바뀌어도 복귀 시점에 갱신된다 (`lib/core/today.dart`).
- **사주와 궁합은 해시가 아니라 실제 만세력 계산이다.** 절기 경계까지 다루는
  `lunar` 패키지로 네 기둥을 뽑고, 궁합은 일간 오행 상생·상극과 띠 삼합·육합·
  원진으로 점수를 만든 뒤 **그 근거를 항목별로 화면에 그대로 보여준다.**
  점수는 A가 봐도 B가 봐도 같도록 순서 없는 쌍으로 계산한다.
- 음력으로 입력한 생일은 양력으로 변환해 저장한다. 예전에는 음력을 골라도
  양력과 같은 결과가 나왔다.
- 기록·일기는 기기에만 저장된다(`lib/core/record_store.dart`). 적중률은
  기록이 3일 이상 쌓이기 전에는 보여주지 않는다.
- 태어난 시간은 사주 방식대로 **두 시간짜리 12시진**으로 받는다. 같은 시진 안에서는
  결과가 같으므로 분 단위 입력은 정확도에 기여하지 않는다.
- 앱 전체가 한국어로 고정돼 있다 (`flutter_localizations`). 날짜 선택기와
  기본 버튼(취소/확인)까지 한글로 나온다.

### 실기기에서 확인한 것

- 리워드 광고 전체 흐름 (블러 → 영상 → 보상 지급 → 잠금 해제 → 앱 재시작 후에도 유지)
- 타로 3장 뒤집기, 카드 중복 없음, 과거·현재·미래 해석
- 매일 알림이 실제로 등록됨 (`dumpsys alarm`으로 다음 날 08:00 예약 확인)
- 광고 재고가 없을 때의 대비 동작 ("영상을 불러올 수 없어 그대로 열어드렸어요")
- 날짜가 실제로 넘어갈 때 연속 접속 배지 증가 + 운세 갱신 + 타로 재개방
- 기록·일기가 앱 재시작 후에도 유지됨, 최근 상대 삭제가 즉시 반영됨
- 궁합 공유 시트가 열리고 이미지가 첨부됨
- 기능별 잠금이 서로 독립적으로 동작 (타로를 열어도 궁합은 잠긴 상태 유지)
- **릴리스(R8) 빌드에서 전 화면 통과** — 광고·알림·공유 모두 동작
- logcat에 예외 0건

---

## 수익화

| 광고 | 위치 | 설정 |
|---|---|---|
| 배너 | 모든 화면 하단 | 상시 |
| 전면 | 화면 전환 시 | 세션당 최대 2회, 3번째 전환마다 |
| **리워드** | 상세 해설 · 타로 해석 · 궁합 해설 | 주 수익원 (배너 단가의 5~10배). 셋이 각각 따로 열린다 |

> 기록·일기·적중 피드백·공유 이미지에는 광고를 걸지 않았다. 사용자 본인이
> 쓴 내용을 보려고 광고를 봐야 하면 앱을 다시 열 이유 자체가 사라진다.

- `lib/core/ad_ids.dart` — **AdMob 실 ID 반영 완료** (앱 ID + 광고 단위 3개).
  debug 빌드는 자동으로 테스트 ID를 쓰고, release 빌드에서만 실 광고가 나간다.
  iOS 단위는 아직 없어서 iOS에서는 테스트 ID로 되돌아간다.
- `lib/core/consent.dart` — 유럽(EEA) 사용자 동의 처리. 없으면 유럽 수익이 0이 된다.
  AdMob 콘솔의 동의 메시지도 **유럽(GDPR)·미국 주법 둘 다 게시 완료 (2026-08-30)** —
  앱 코드와 콘솔 설정이 둘 다 있어야 동의창이 실제로 뜬다.
- 광고가 안 뜰 때는 콘텐츠를 그냥 열어준다. 광고 때문에 앱을 못 쓰게 만들면
  이탈이 광고 수익보다 크다.

---

## 릴리스 빌드 설정

| 항목 | 파일 | 내용 |
|---|---|---|
| 서명 키 | `~/haru-upload-key.jks` + `android/key.properties` | 생성 완료, 빌드 통과 확인. **클라우드 백업 완료 (2026-08-30)** |
| 서명 설정 | `android/app/build.gradle.kts` | `key.properties`가 있으면 자동으로 릴리스 서명 |
| 코드 축소 | 같은 파일 | R8 활성화 (`isMinifyEnabled`, `isShrinkResources`) |
| ProGuard 예외 | `android/app/proguard-rules.pro` | 광고·알림·Flutter·androidx.work/Room 클래스 보존 |
| 키 유출 방지 | `.gitignore` | `key.properties`, `*.jks` 제외 |

> ProGuard 규칙이 없으면 **release 빌드에서만** 광고와 알림이 조용히 죽는다.
> debug에서는 절대 재현되지 않아서 찾기 어려운 문제라 미리 넣어뒀다.
>
> 실제로 겪었다: 광고 SDK가 끌어오는 `androidx.work`(내부적으로 옛 Room을 쓴다)
> 때문에 릴리스 빌드가 **첫 화면을 그리기도 전에 죽었다.** 규칙을 추가해
> 해결하고 릴리스 빌드로 전 화면을 다시 확인했다.

---

## 디자인 자료

| 항목 | 파일 |
|---|---|
| 앱 아이콘 | `assets/icon/icon.png`, `icon_foreground.png` (안드로이드 적응형 대응) |
| 스플래시 | `assets/icon/splash.png` (안드로이드 12 별도 규격 포함) |
| 폰트 | `assets/fonts/Pretendard-*.otf` (상업적 이용 가능, 라이선스 파일 포함) |
| 생성 스크립트 | `tool/make_icon.py` |

폰트를 앱에 넣은 이유: 기기 기본 한글 폰트가 제조사마다 달라서
넣지 않으면 사용자마다 글자 크기와 줄바꿈이 다르게 보인다.

---

## 스토어 제출 자료

| 항목 | 파일 |
|---|---|
| Play Console 입력값 전체 | `store/listing.md` |
| 앱 아이콘 512×512 | `store/app_icon_512.png` |
| 그래픽 이미지 1024×500 | `store/feature_graphic_1024x500.png` |
| 스크린샷 1080×2400 × 8장 | `store/screenshots/01~08.png` (**피벗 반영해 2026-08-30 재촬영**) |
| 업로드할 앱 번들 | `build/app/outputs/bundle/release/app-release.aab` (68.7MB) |

`store/listing.md`에는 앱 이름·설명뿐 아니라 **데이터 보안 설문, 콘텐츠 등급 설문,
타겟 연령의 정답**까지 이 앱 기준으로 정리돼 있다. 그대로 답하면 된다.

**스크린샷 순서 (2026-08-30 재촬영):**

| # | 화면 | 문구 |
|---|---|---|
| 01 | **인연 지도** (5개 섹터에 지인 6명) | 매일 새로 그려지는 나의 인연 지도 |
| 02 | **관계 상세** (점수 + 근거 표) | 오늘 이 사람과 나는 어떤 사이일까요 |
| 03 | 초대 화면 | 초대코드 하나로 연결 |
| 04 | 홈 (총운) | 매일 아침, 오늘의 운세를 확인하세요 |
| 05 | 세부 운세 + 행운 | 총운부터 애정·금전·직장·건강까지 |
| 06 | 사주 원국 | 내 사주 원국을 직접 계산해드립니다 |
| 07 | 타로 | 매일 새로 뽑는 타로 3장 |
| 08 | 운세 기록 | 어제 운세가 맞았는지 기록해보세요 |

> **인연 지도를 1번에 둔 이유:** 스토어 방문자가 실제로 보는 건 첫 장 하나다.
> 운세·타로·사주는 경쟁 앱에 다 있고, 인연 지도만 이 앱에 있다.
>
> 촬영 조건은 `tool/make_screenshots.py` 상단 주석에 적어뒀다. 요점 두 가지 —
> `AdService.init()`을 부르지 않는 임시 진입점으로 띄워 **배너 광고를 없앤 상태**로
> 찍었고(스토어 이미지에 광고가 찍히면 설치율이 떨어진다),
> 지인 생년월일을 **2일 간격**으로 심어 일간 오행 5종이 다 나오게 해서
> 지도의 5개 섹터가 모두 채워지게 했다.
>
> 03번에 찍혀 있던 실제 초대코드는 **폐기하고 새 코드를 발급**했다.
> 스토어에 공개되는 이미지에 살아 있는 초대코드가 있으면 아무나 연결을 시도할 수 있다.

---

## Play Console 앱 콘텐츠 설문 (2026-09-03 완료)

대시보드 **"앱 설정 완료"** 체크리스트 11개가 전부 채워졌다.

| 설문 | 답 |
|---|---|
| 개인정보처리방침 | https://crayon-go.github.io/haru-unse-docs/privacy.html |
| 앱 액세스 (로그인 세부정보) | 일부 제한 + `test1@neowana.app` / `<redacted>` |
| 광고 | 예, 앱에 광고가 있습니다 |
| 콘텐츠 등급 | "다른 모든 앱 유형" · 9문항 전부 아니요 → **전체이용가 / PEGI 3 / 한국 3세 이상** |
| 타겟층 및 콘텐츠 | 만 18세 이상 |
| 데이터 보안 | 6종 신고 (이름·이메일·사용자 ID·기타 정보·기타 UGC = 수집·선택·앱 기능 / **광고 ID = 수집+공유·필수·광고** ) |
| 정부 앱 · 금융 · 건강 | 전부 해당 없음 |
| 앱 카테고리 · 연락처 | 앱 / **엔터테인먼트**, `mintchoco.biz@gmail.com` |

두 가지를 기록해둔다:

1. **아직 Google에 전송되지 않았다.** 저장은 초안이고 **게시 개요 → 검토를 위해
   앱 전송**을 눌러야 심사에 들어간다. AAB 업로드와 함께 한 번에 보내면 된다.
2. **콘텐츠 등급의 "사용자 컨텐츠 공유"는 `store/listing.md` 원안(예)과 달리
   "아니요"로 답했다.** 사용자끼리 글·사진·음성을 주고받는 기능이 없고, 상대에게
   보이는 건 본인이 입력한 이름과 사주 요약뿐이기 때문이다. listing.md 7번도
   실제 답 기준으로 고쳐뒀다.

설문 화면을 다시 찾아가는 방법과 단계별 함정은 RELEASE.md **G-3**에 적어뒀다.

---

## 비공개 테스트 업로드 + Play 서명 키 등록 (2026-09-06)

- **비공개 테스트 - Alpha** 트랙에 `1 (1.0.0)` 업로드, 국가 대한민국 (사용자가 직접).
- 업로드 후 새로 생긴 **광고 ID 선언**(`app-content/ad-id-declaration`)을
  "예 / 광고 또는 마케팅"으로 채움 — 이게 비어 있으면 게시 개요의 제출 버튼이 회색이다.
- **Play 앱 서명 키 지문 4개**(기본 키 + 양자내성 하이브리드 키 × SHA-1/256)를
  Firebase Android 앱에 등록. 총 8개. 인증서는 `keymanagement` 화면에서 zip으로
  내려받아 `keytool -printcert`로 뽑았다.
- **아직 안 한 것: 게시 개요 → "검토를 위해 변경사항 12개 제출"** (사용자 몫).
  테스터 이메일 목록도 아직 없다.

콘솔 메뉴가 문서와 달랐던 점 (2026-09 기준):
- 앱 서명 화면은 메뉴에 없다 → 주소 `keymanagement`. 예전 자리(테스트 및 출시 → 앱 무결성)는
  "Google Play로 보호됨으로 이동"이라고만 뜬다.
- 앱 콘텐츠는 **모니터링 및 개선 → 정책 및 프로그램 → 앱 콘텐츠**.
- 비공개 테스트는 **테스트 및 출시 → 테스트 → 비공개 테스트**, 탭은 출시 / 국가·지역 / 테스터.

---

## 법적 문서

| 항목 | 파일 |
|---|---|
| 원문 (앱·웹 공용) | `lib/data/content/legal_text.dart` |
| 앱 내 화면 | `lib/screens/legal_screen.dart` |
| 웹 공개용 HTML | `docs/privacy.html`, `docs/terms.html` |
| **공개된 주소** | https://crayon-go.github.io/haru-unse-docs/ (GitHub Pages, 배포 확인됨) |
| HTML 생성 스크립트 | `tool/make_legal_html.py` |

개인정보처리방침 10개 항목, 이용약관 10개 조항이 작성돼 있다.
엔터테인먼트 목적 고지, 광고 및 광고 ID 수집 안내, 면책 조항이 모두 포함된다.

한 곳(`legal_text.dart`)만 고치면 앱 화면과 웹 페이지가 함께 갱신된다.
연락처는 `mintchoco.biz@gmail.com`으로 채워져 있고 HTML도 공개돼 있다.

---

## 콘텐츠 규모

| 항목 | 파일 | 수량 |
|---|---|---|
| 총운·카테고리 문장 | `lib/data/content/copy_pool.dart` | 등급 6 × 카테고리 6 조합 |
| 행운 아이템·시간대·조언 | `lib/data/content/lucky_pool.dart` | 색/숫자/방향/아이템/음식 |
| 타로 카드 | `lib/data/content/tarot_deck.dart` | 정방향·역방향 해석 각각 |
| 사주 해설 | `lib/data/content/saju_text.dart` | 일간·오행별 성향 문장 |
| 궁합 해설 | `lib/data/content/compat_text.dart` | 등급별 문구 + 오행·띠 관계 해설 |

문장을 늘리는 방법은 RELEASE.md 마지막 "콘텐츠 늘리기"에 있다.
코드를 건드릴 필요 없이 이 파일들에 문장만 추가하면 된다.

---

## 현재 버전

```
pubspec.yaml → version: 1.0.0+1
패키지 이름   → com.mintchoco.neowana
앱 표시 이름  → 너와 나의 운세
```

Play Console에 새 빌드를 올릴 때마다 `+1` 뒤의 숫자를 올려야 한다.
(`1.0.0+1` → `1.0.0+2` → ...) 같은 숫자로는 업로드가 거부된다.
