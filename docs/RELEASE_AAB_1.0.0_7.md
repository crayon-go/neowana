# Android 릴리스 AAB 준비 결과 (버전 7)

2026-09-29 `pubspec.yaml`을 `1.0.0+7`로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 6 기록](RELEASE_AAB_1.0.0_6.md)을 본다. 버전 6 이후 변경은 다음과 같다.

- 매일 알림 문구를 날짜마다 다르게(궁합 좋은 인연 이름·점수 / 그날 총운)(`bea18ce`)
- 내 초대코드로 친구가 연결하면 초대한 사람에게 푸시(FCM, '인연 연결' 채널)(`c70aa5e`)
- 개인정보처리방침에 푸시 토큰 수집·발송·삭제 반영(`80fbf7f`), 데이터 보안 기기 ID에 '앱 기능' 목적 추가

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `80fbf7f` + 버전 변경. 앱 소스에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `7` |
| 크기 | 73,043,569 bytes, 약 73.0 MB |
| SHA-256 | `fed33f0f81d8b59ff4cd316d5ab25db480a0efb72c0c237aa97ff0983ab4ea59` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 6과 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- `flutter analyze`, `flutter test`(1175개), 빌드, `jarsigner` 모두 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- AAB 매니페스트에 `FlutterFirebaseMessagingService`, `com.google.firebase.MESSAGING_EVENT`, `POST_NOTIFICATIONS`가 들어간 것을 확인했다.
- 서버 쪽(규칙 `pushTokens`, 서비스 계정 `neowana-push`, 함수 `notifyInviterOnConnection`)은 같은 날 운영에 배포했다.
- bundletool이 로컬에 없어 `validate`는 하지 않았다. 실제 푸시 수신은 테스터 기기에서 확인한다([보류 목록](DEFERRED_CHECKS.md)).

## 비공개 테스트 트랙 반영 (2026-09-29)

- 비공개 테스트 - Alpha 트랙에서 새 버전(`releases/7`)을 만들고 위 AAB를 직접 업로드했다. 출시명 `7 (1.0.0)`.
- 버전 6은 제출 전이라 테스터가 5에서 바로 7로 넘어간다. 그래서 출시 노트(ko-KR)에 버전 6 변경도 함께 적었다.
- 검토 화면은 "출시 준비됨"이었다. 저장 후 게시 개요 대기는 "7 (1.0.0) 전체 출시 시작"(버전 6 대체)과 데이터 보안 변경, 2건이다(미제출).
- 데이터 보안은 기기 또는 기타 ID의 수집 목적이 앱 기능·애널리틱스·광고 또는 마케팅이 됐다. 공유 목적은 광고 또는 마케팅 그대로다.
