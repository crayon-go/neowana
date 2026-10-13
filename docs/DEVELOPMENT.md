# 개발·배포 준비

이 문서는 현재 소스의 준비 절차다. `RELEASE.md`와 `DONE.md`의 완료 표시는 과거 이력이며, 운영 상태나 출시 승인을 뜻하지 않는다.

최신 진행 상태와 남은 작업은 [2026-10-14 출시 준비 상태](RELEASE_READINESS_2026-10-14.md)를 본다.
[12단계 최종 판정·인수인계](AUDIT_STAGE12.md)는 이전 감사 시점의 기록이다.

현재 출시 대상은 Android뿐이다. iOS 작업은 사용자 결정으로 추후 진행하며 아래 iOS 조건은 향후 참고용이다.

## 도구와 의존성

| 용도 | 검증 기준 |
| --- | --- |
| Flutter / Dart | Flutter 3.47.0 stable / Dart 3.13.0. 패키지 최소 조건은 Flutter 3.44.0 / Dart 3.12.0 |
| Android | JDK 17, Flutter가 요구하는 Android SDK·NDK 및 라이선스 |
| Functions | Node 22.23.1, npm, `functions/package-lock.json` |
| 규칙 에뮬레이터 | Java 21 이상, Firebase CLI 15.28.2, Bash, lsof |
| 약관 HTML 생성 | Python 3 표준 라이브러리 |
| iOS | macOS/Xcode 필요. 아래 출시 차단 조건을 별도로 해결해야 함 |

잠금 파일은 함께 관리한다. 의존성을 임의로 올리지 말고 아래 명령을 사용한다.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
npm ci --ignore-scripts --prefix functions
npm --prefix functions run build
npm --prefix functions test
npm ci --ignore-scripts --prefix tool/rules_test
npm --prefix tool/rules_test test
```

Firebase CLI가 없다면 `npm install --global --ignore-scripts firebase-tools@15.28.2`로 설치한다. 도구 업그레이드는 버전·잠금 파일·검증 결과를 함께 검토한다. `npm audit`는 출시 전 별도로 확인하며, 자동 `--force` 수정은 하지 않는다.

새 체크아웃에는 `android/local.properties`, Android wrapper 실행 파일/JAR, iOS `Generated.xcconfig` 등 생성물이 없을 수 있다. Flutter 의존성 복원·플랫폼 빌드로 먼저 준비하고 직접 Gradle 명령을 사용한다. 수동으로 다른 프로젝트의 생성물을 복사하지 않는다. iOS는 Flutter가 생성하는 Swift Package 구성도 사용하므로 CocoaPods 설치만으로 준비가 끝나지 않는다.

## 운영과 격리 테스트

- 일반 `flutter run`은 저장소의 운영 Firebase 클라이언트 설정을 읽는다. 기기 에뮬레이터에서 실행한다고 Firebase까지 로컬로 바뀌지는 않는다.
- 위 Flutter 위젯 테스트는 fake/mock을 사용한다. 로그인된 실제 앱에서 같은 조작을 대신 수행하지 않는다.
- `npm --prefix tool/rules_test test`는 CLI 버전과 포트 점유를 확인하고, 로그인 정보가 없는 임시 HOME에서 **demo-neowana** Firestore만 실행한다. 환경의 Firebase/GCP 자격정보 경로·프로젝트 충돌 값을 전달하지 않으며, 테스트가 끝나면 자신이 시작한 에뮬레이터와 임시 HOME을 정리한다.
- 규칙 검사는 `firebase.rules-test.json`의 전용 포트 18080(Firestore)·14400(hub)·14500(logging)·19150(websocket)을 사용한다. 개발용 8080 등과 분리하며, 전용 포트가 사용 중이면 중단한다. 기존 프로세스를 종료하거나 다른 에뮬레이터를 재사용하지 않는다.
- 규칙 실행에는 대상 검증 가드, 기본·1/2/3단계 회귀, 6단계 연락처·7단계 푸시 회귀가 모두 포함된다.
- 실제 Functions callable·Auth·Firestore trigger의 통합 검증은 [계정 삭제 문서](ACCOUNT_DELETION.md#local-verification-and-ports)의 별도 격리 절차다. 서버 단위 테스트가 이 통합 검증이나 운영 Scheduler/IAM 검증을 대신하지 않는다.
- 운영 명령은 릴리스 담당자의 별도 승인과 명시적 프로젝트 선택이 필요하다. 개발 환경의 기본 프로젝트에 의존하지 않는다.

## 커밋 전 로컬 검사

GitHub은 커밋·푸시 보관용으로만 쓴다. GitHub Actions CI는 2026-10-13 사용자 결정으로 없앴다(혼자 쓰는 저장소에 과하고 실패 메일만 쌓였음). 같은 검사를 커밋 전에 로컬에서 돌린다.

- 항상: `flutter analyze`, `flutter test`(약관 본문과 HTML 일치 포함).
- Android 네이티브·Gradle·의존성을 건드렸으면: `flutter build apk --debug`.
- `functions/`를 고쳤으면: `npm --prefix functions run build && npm --prefix functions test`.
- `firestore.rules`를 고쳤으면: `npm --prefix tool/rules_test test`.

이미지 비교는 [운영체제별 golden 기준](../test/goldens/README.md)의 `macos/`만 갱신한다. 기준 이미지를 자동 갱신하거나 실패를 무시하지 않는다.

### 커밋과 푸시

혼자 개발하는 저장소라 PR 없이 main에 바로 커밋·푸시한다(2026-09-28 결정). main 푸시는 아무것도 배포하지 않으므로 사용자에게 닿지 않는다.

1. 위 로컬 검사를 통과시킨다. 판정은 종료 코드로 한다.
2. staged 내용에 비밀 파일(`android/key.properties`, `*.jks` 등)이 없는지 확인한다. 강제 push·이력 재작성은 하지 않는다.
3. 운영 반영(`firebase deploy`, AAB 업로드·제출)은 푸시와 별개다. 반영 직전 커밋에서 로컬 검사를 다시 통과시킨다.

## Android 서명

`android/key.properties.example`은 실제 자격정보가 없는 자리표시자 템플릿이다. 실제 설정은 무시되는 `android/key.properties`에 두고 키·비밀번호는 비밀 저장소로 관리한다. `storeFile` 상대 경로 기준은 설정 파일 위치가 아니라 **android/app/** 이다.

Gradle 명령은 `android/`에서 실행한다.

```sh
./gradlew :app:validateReleaseSigning --console=plain
```

`-PneowanaSigningProperties=<path>`는 기본 파일을 완전히 대체한다. 상대 경로는 `android/` 기준이며 없는 경로를 지정해도 기본 키로 돌아가지 않는다. 격리 검증에서 사용할 수 있고, 실제 비밀번호를 명령 인자에 넣어서는 안 된다.

검증은 설정 파일·필수 값·키 파일의 존재와 읽기 가능 여부만 확인한다. 비밀번호, 업로드 인증서 일치, Play 수락 여부는 실제 서명·배포 준비 시 별도로 확인한다. 릴리스는 설정이 없거나 불완전하면 실패하며 debug 키로 자동 서명하지 않는다. debug 빌드는 릴리스 비밀 없이 가능하다.

## 자격정보와 문서

- `.env*`, 서비스 계정 JSON, Android 키, Apple 서명 자료 등은 ignore 대상이다. 이름을 바꾼 비밀까지 자동 탐지하는 보안 검사기는 아니므로 커밋 전 실제 staged 내용을 검토한다.
- `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, `lib/firebase_options.dart`는 Firebase 공개 클라이언트 설정이며 서비스 계정 비밀 키와 다르다. 무조건 지우거나 ignore하지 않는다. 접근 통제는 서버 규칙·Auth·적절한 API 제한으로 확인한다.
- ignore 또는 현재 문서의 비밀 제거는 Git 이력과 이미 발급된 자격정보를 무효화하지 않는다. 이전 노출 가능성이 있는 업로드 키·비밀번호 등은 담당자가 별도 승인 후 교체/재설정과 이력 정리 필요성을 판단한다. 이력 재작성·강제 push를 자동 수행하지 않는다.
- 약관은 `lib/data/content/legal_text.dart`가 원본이며 `python3 tool/make_legal_html.py`로 HTML을 갱신한다. 생성과 공개 사이트 게시는 다른 작업이다.

## 출시 차단 조건

1. 로컬 rules·Functions·클라이언트 수정이 함께 검토되어야 한다. 특히 새 삭제 job 게이트와 구버전 직접 삭제 방식의 호환/업그레이드 경로를 정하고 [필수 출시 조건](ACCOUNT_DELETION.md#required-rules-and-release-gates)을 충족해야 한다. rules 단독 배포나 규칙 완화로 되돌리는 방식은 금지한다.
2. Functions v2 관련 요금제·API·IAM·Eventarc·Scheduler·예산 경보를 확인한다. 실제 완료 작업의 30일 보존과 TTL, 실패 재시도·모니터링을 검증한다. 무료 운영을 보장하지 않는다.
3. 운영 규칙의 실제 적용, 계정 삭제 완료, 로그인, 알림·광고 동의·공유를 실기기에서 승인된 계정으로 확인한다. 테스트용 데이터도 운영에 자동 생성하지 않는다.
4. Android 업로드 키 인증서·버전 코드·스토어 문구·공개 약관을 확인한다. 커밋·push·서명 릴리스 빌드·업로드는 담당자의 명시적 승인 단계다.
5. iOS는 이번 출시 범위에서 제외한다. 소스의 Firebase iOS 옵션·plist·URL scheme·entitlements 준비는 실제 Xcode 빌드·서명·로그인·삭제 검증 완료를 뜻하지 않는다. 향후 실제 기기에서 별도로 확인한다.
6. 출시 대상 커밋에서 로컬 검사를 통과시킨다. 아직 커밋하지 않은 파일을 검증·반영 완료로 간주하지 않으며 전체 작업 트리를 무조건 stage하지 않는다.
