# 개발·배포 준비

이 문서는 현재 소스의 준비 절차다. `RELEASE.md`와 `DONE.md`의 완료 표시는 과거 이력이며, 운영 상태나 출시 승인을 뜻하지 않는다.

현재 출시 판정과 남은 항목의 완료 기준은 [12단계 최종 판정·인수인계](AUDIT_STAGE12.md)를 따른다.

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

잠금 파일은 함께 관리한다. CI와 로컬에서는 의존성을 임의로 올리지 말고 아래 명령을 사용한다.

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
- 8080·4400·4500·4000·9150 포트가 사용 중이면 중단한다. 다른 작업자의 프로세스를 종료하거나 기존 에뮬레이터에 테스트를 실행하지 않는다.
- 규칙 실행에는 대상 검증 가드, 기본·2/3단계 회귀, 6단계 연락처 회귀가 모두 포함된다.
- 실제 Functions callable·Auth·Firestore trigger의 통합 검증은 [계정 삭제 문서](ACCOUNT_DELETION.md#local-verification-and-ports)의 별도 격리 절차다. CI의 서버 단위 테스트가 이 통합 검증이나 운영 Scheduler/IAM 검증을 대신하지 않는다.
- 운영 명령은 릴리스 담당자의 별도 승인과 명시적 프로젝트 선택이 필요하다. 개발 환경의 기본 프로젝트에 의존하지 않는다.

## CI

`.github/workflows/ci.yml`은 main push, main 대상 PR, 수동 실행에 대응한다.

- `Flutter checks and debug APK`: 잠금 파일 복원, 정적 분석, 전체 Flutter 테스트, debug APK 빌드. 약관 본문과 HTML 일치도 기존 테스트가 확인한다.
- `Functions and Firestore rules`: 잠금 파일 복원, 서버 구문·단위 테스트, 격리된 Firestore 규칙 테스트.
- Actions는 커밋 SHA로 고정한다. `contents: read`만 허용하고 checkout 자격정보를 남기지 않는다. `pull_request_target`, 배포 명령, 운영 비밀·서명 키·OIDC 권한은 사용하지 않는다.
- Android 작업은 Gradle heap 3GB·worker 2개로 제한한다. 캐시는 속도 개선용이며 잠금 파일을 대체하지 않는다.
- debug 산출물은 컴파일 확인용이다. Play 배포용 AAB 생성·서명·업로드와 iOS archive는 CI 범위가 아니다.

이미지 비교는 [운영체제별 golden 기준](../test/goldens/README.md)을 사용한다. macOS와 Linux의 글자 렌더링 차이를 분리하되 정확 픽셀 비교를 유지한다. CI는 기준 이미지를 자동 갱신하거나 실패를 무시하지 않는다. 합성 화면의 실패 이미지 산출물은 7일간 보존한다.

`5f015ca`의 [GitHub CI](https://github.com/crayon-go/neowana/actions/runs/35674306708)에서 두 job이 모두 성공했다. 2026-09-22 브랜치 보호·ruleset API는 관리자 권한에도 비공개 저장소의 요금제 제한으로 403을 반환했다. 사용자는 현재 GitHub 요금제와 비공개 상태를 유지하기로 했다.

### 수동 PR 병합 절차

브랜치 보호와 필수 검사 강제는 적용되지 않는다. 아래는 사람이 지키는 절차이며 직접 push·강제 push·브랜치 삭제·실패한 검사에서의 병합을 GitHub가 막아주는 것은 아니다.

1. 이후 변경은 작업 브랜치에서 main 대상 PR로 검토한다. main 직접 push·강제 push·삭제를 하지 않는다.
2. diff와 비밀 파일 포함 여부를 확인하고 PR 템플릿의 변경 범위·검증·배포 영향을 작성한다. CI 자체의 변경도 검사 생략이나 실패 무시가 없는지 검토한다.
3. PR 최신 커밋의 `Flutter checks and debug APK`와 `Functions and Firestore rules`가 모두 success인지 확인한다. 이전 커밋의 성공이나 queued·skipped·cancelled 상태로 병합하지 않는다.
4. 검사 뒤 커밋 또는 main 기반이 바뀌면 기반을 동기화하고 해당 PR 검사를 다시 확인한다. 확인한 커밋·CI 링크·검토 결과를 PR에 남긴 뒤 병합한다.
5. 병합 후 main의 CI도 확인한다. 실패하면 출시를 중단하고 수정 PR로 해결한다. PR 병합은 운영 배포나 유료 서비스 활성화 승인이 아니다.

PR 템플릿과 이 지침은 저장소에 반영된 뒤 사용한다. 템플릿 체크박스도 강제 보안 장치는 아니다. 이 결정은 GitHub 요금제에 대한 것이며 Firebase 결제·API·IAM 변경 승인을 포함하지 않는다.

## Android 서명

`android/key.properties.example`은 실제 자격정보가 없는 자리표시자 템플릿이다. 실제 설정은 무시되는 `android/key.properties`에 두고 키·비밀번호는 비밀 저장소로 관리한다. `storeFile` 상대 경로 기준은 설정 파일 위치가 아니라 **android/app/** 이다.

Gradle 명령은 `android/`에서 실행한다.

```sh
./gradlew :app:validateReleaseSigning --console=plain
```

`-PneowanaSigningProperties=<path>`는 기본 파일을 완전히 대체한다. 상대 경로는 `android/` 기준이며 없는 경로를 지정해도 기본 키로 돌아가지 않는다. CI나 격리 검증에서 사용할 수 있고, 실제 비밀번호를 명령 인자에 넣어서는 안 된다.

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
5. iOS는 이번 출시 범위에서 제외한다. 향후 진행 시 Dart Firebase 옵션의 iOS 미지원, Xcode Firebase plist 연결·Google URL scheme·Apple capability/entitlements·서명 team을 해결하고 실제 로그인과 삭제를 검증해야 한다.
6. 출시 대상 커밋의 GitHub/Linux CI 성공과 위 수동 PR 절차 준수를 확인한다. 아직 커밋하지 않은 파일을 검증·반영 완료로 간주하지 않으며 전체 작업 트리를 무조건 stage하지 않는다.
