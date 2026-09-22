# 11단계 결과: GitHub·환경·배포 체계

확인일: 2026-09-21. 전체 12단계 중 11단계의 로컬 수정·검증 결과다.

## 확인한 현황

- GitHub 저장소는 private, 기본 브랜치는 main이다. 읽기 전용 API 확인 시 등록된 Actions workflow는 0개이며 main 보호가 꺼져 있었다.
- Android는 서명 설정이 없으면 릴리스에도 debug 키를 사용하는 경로가 있었다.
- README의 Cloud Functions 미사용 안내와 오래된 테스트 개수, 출시 문서의 무료 운영 보장·debug 서명 대체 안내가 현재 구현과 맞지 않았다.
- Dart 선언 최소 버전은 잠긴 의존성의 요구보다 낮았다. iOS Firebase·서명·로그인 설정도 별도 출시 준비가 필요하다.

## 로컬 변경

- `.github/workflows/ci.yml` 추가: Flutter 분석·전체 테스트·debug APK와 서버 단위·Firestore 규칙 검사를 두 job으로 구성했다. main push/PR 및 수동 실행에 대응하고 운영 비밀·서명·배포는 포함하지 않는다.
- Actions를 커밋 SHA로 고정하고 읽기 권한, checkout 자격정보 미보존, 중복 실행 취소와 timeout을 적용했다. Flutter 3.47.0, Node 22.23.1, Firebase CLI 15.28.2를 검증 기준으로 명시했다.
- `tool/rules_test/run.sh`로 로컬/CI 규칙 실행을 통일했다. CLI 버전·포트 점유 확인, 임시 HOME·자격정보 환경 분리, demo 프로젝트 고정, 기본/2/3/6단계 규칙 검사를 포함한다. 6단계 진입점도 대상 격리 가드 검사에 추가했다.
- Android 릴리스에서 debug 서명 대체를 제거했다. `preReleaseBuild`가 설정·필수 값·키 파일 검사를 거치며, debug 빌드는 해당 정보 없이 가능하다. 별도 설정 경로 override와 비밀 없는 템플릿을 추가했다.
- `.gitignore`에 환경 파일·서비스 계정·Apple 서명 자료·Firebase 로컬 상태 보호를 보완했다. 공개 Firebase 클라이언트 설정과 예제 파일은 제외하지 않는다.
- SDK 선언을 Dart 3.12 이상 / Flutter 3.44 이상으로 맞췄다. 새 언어 기준의 분석 경고 4건은 private named initializing formal로 정리했으며 외부 생성자 인자 이름과 동작은 유지한다.
- README·RELEASE의 오래된 안내를 수정하고 `docs/DEVELOPMENT.md`에 준비 명령·CI 경계·서명·자격정보·동시 배포 조건·iOS 차단 조건을 정리했다.
- 전체 테스트에서 발견한 오래된 알림 기대값 1건을 수정했다. 알림 OFF fixture에서는 권한을 요청하지 않는 것이 현재 계약이다. 제품 알림 로직은 이번 단계에서 바꾸지 않았다.

## 검증 결과

| 검사 | 결과 |
| --- | --- |
| `flutter pub get --enforce-lockfile` | 성공, 의존성 업그레이드 없이 복원 |
| Flutter 전체 테스트 | 최종 1,135개 통과 |
| 생성자·인연 테스트 선택 재검사 | 113개 통과, 전체 검사와 중복 |
| `flutter analyze --no-pub` | No issues found |
| Functions 구문·단위 검사 | 성공, 30개 통과 |
| 격리된 Firestore 규칙 검사 | 262 + 65 = 327개 통과 |
| 대상 프로젝트·호스트 가드 | 33개 통과 |
| Android 서명 입력 검증 | 현재 설정 통과; 누락·필수 값 누락·없는 키 파일은 예상대로 실패 |
| 서명 정보 없는 debug 빌드 | 누락 파일과 불완전 파일 override 각각 성공 |
| 최종 Flutter debug APK | CI와 같은 Gradle heap/worker 설정으로 성공 |
| workflow YAML / Bash 문법 | 파싱·job 존재 확인 / `bash -n` 통과 |
| ignore 확인 | 비밀 파일 패턴은 차단, 공개 클라이언트 설정·예제는 유지 |
| `git diff --check` | 통과 |

첫 전체 Flutter 실행은 1,134개 통과·1개 오래된 기대값 실패였다. 해당 테스트와 SDK 선언 변경에 따른 분석 경고를 정리한 뒤 최종 전체 검사는 `flutter test --no-pub --reporter failures-only`로 통과했다.

규칙 검사는 기존 로그인 정보를 분리한 `demo-neowana`에서만 실행했고 에뮬레이터는 정상 종료했다. 최종 APK는 `build/app/outputs/flutter-apk/app-debug.apk`이며 배포용이 아니다. 기존 Java native access·FlutterFire Kotlin Gradle Plugin·SDK XML 경고는 남아 있다.

## 미완료·승인 경계

- 워크플로는 로컬 파일만 추가했다. GitHub/Linux runner에서 실제 실행하거나 main 필수 검사·보호를 적용하지 않았다. Actions 자체의 원격 실행 성공을 주장하지 않는다.
- Android 키의 존재 검사는 비밀번호·인증서·Play 수락 검증을 대신하지 않는다. 릴리스 AAB와 iOS archive는 만들지 않았다.
- 이번에는 서버 계정 삭제의 5분 경과를 포함한 전체 callable/trigger 통합 검사를 반복하지 않았다. 별도 출시 전 검증은 `ACCOUNT_DELETION.md`를 따른다.
- 운영 rules·Functions 배포, 요금제/API/IAM/TTL/App Check 설정, 실제 계정·운영 데이터 변경, 자격정보 교체·Git 이력 정리는 하지 않았다. 이전 단계의 운영 보안 위험이 로컬 수정만으로 해결된 것은 아니다.
- 실기기 로그인·알림·광고·공유·접근성, 공개 약관 게시와 iOS 준비는 아직 별도 확인 사항이다.
- 기존 단계의 수정·untracked 파일을 보존했다. 커밋·push·PR·배포는 하지 않았다.

## 다음 단계

12단계는 최종 출시 준비 점검이다. 완료된 로컬 작업과 운영 반영·실기기 검증이 남은 항목을 분리하고, 출시 가능 여부·차단 조건·실행 우선순위·인수인계 목록을 확정한다. 실제 커밋·push·운영 배포는 12단계 승인만으로 수행하지 않는다.
