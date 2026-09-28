# Android 릴리스 AAB 준비 결과 (버전 5)

2026-09-28 `pubspec.yaml`을 `1.0.0+5`로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 4 기록](RELEASE_AAB_1.0.0_4.md)을 본다. 버전 4 이후 변경은 다음과 같다.

- 별자리 인연 지도(PR #7~#10)
- 태어난 시간을 분까지 입력
- 이름(닉네임) 필수
- 인연 탭 기본 화면을 지도로 변경(`3845db0`)

분 입력을 검증하는 Firestore 규칙은 같은 날 운영에 배포했다. 버전 4 이하처럼 `birthMinute`가 없는 저장도 계속 허용한다.

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `3845db0` + 버전 변경. 앱 소스에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `5` |
| minSdk / targetSdk | `24` / `36` |
| 크기 | 71,625,027 bytes, 약 71.6 MB |
| SHA-256 | `d97550da39ce9fc63dc64143aec70cb6878ed896db4479e597050bc9e1f4eb1d` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 4와 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- 빌드 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- `jarsigner` 종료 코드 0(`jar verified.`)이고, 인증서 SHA-256이 기존 업로드 인증서와 같다. 자체 서명·타임스탬프 없음 경고는 업로드 키에서 정상이다.
- 기반 커밋은 `flutter test` 전체와 `flutter analyze`, 규칙 테스트가 모두 종료 코드 0이었고 CI도 통과했다.
- bundletool이 로컬에 없어 `validate`와 `dump manifest`는 하지 않았다.
- 실제 기기 설치·실행은 하지 않았다([보류 목록](DEFERRED_CHECKS.md)).

## 비공개 테스트 트랙 반영 (2026-09-28)

- 비공개 테스트 - Alpha 트랙에서 새 버전(`releases/5`)을 만들고 위 AAB를 직접 업로드했다.
  - 출시명은 `5 (1.0.0)`이다.
  - 출시 노트는 ko-KR 1개 언어로, 분 입력·이름 필수·지도 기본을 적었다.
- 검토 화면은 "출시 준비됨"이었고 지원 기기 변화는 없었다. 출시 비율은 100%다.
- 저장해서 게시 개요에 "5 (1.0.0) 전체 출시 시작" 1건을 담았다. 같은 날 사용자가 제출했고, 게시 개요의 "검토 중인 변경사항"에 올라간 것을 확인했다.
- 스토어 등록정보 이미지와 데이터 보안 신고는 변경하지 않았다.
