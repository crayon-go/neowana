# Android 릴리스 AAB 준비 결과 (버전 4)

2026-09-26 `pubspec.yaml`을 `1.0.0+4`로 올려 서명 AAB를 만들었다. 콘솔 최고 버전 코드는 2026-09-25 확인 기준 3이다([버전 3 기록](RELEASE_AAB_1.0.0_3.md)). 버전 3 대비 변경은 인연 탭의 어두운 테마 통일(PR #3)이다.

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `e29c351`(PR #3 병합) + 이 브랜치의 버전 변경. 앱 소스에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `4` |
| minSdk / targetSdk | `24` / `36` |
| 크기 | 70,891,410 bytes, 약 70.9 MB |
| SHA-256 | `e14969f9730bcb4be70dd7ed22595c081675fa7f0c8694c729635154c0a19404` |
| debuggable / testOnly | 병합 manifest에 지정 없음(릴리스 기본값 false) |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 3과 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- 빌드 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- `jarsigner` 종료 코드 0(`jar verified.`), 인증서 SHA-256이 기존 업로드 인증서와 일치.
- 패키지·버전·SDK는 Gradle 병합 manifest(`processReleaseManifest`)로 확인했다. 이번에는 bundletool이 로컬에 없어 `validate`·`dump manifest`와 16KB 정렬 재검사를 반복하지 않았다. 네이티브 의존성 변경은 없다.
- 실제 기기 설치·실행은 하지 않았다([보류 목록](DEFERRED_CHECKS.md)).

## 경계

- Play 업로드·출시는 이 문서 작성 시점에 하지 않았다. 스토어 등록정보 이미지와 데이터 보안 신고는 별도 승인 항목이다.
