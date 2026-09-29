# Android 릴리스 AAB 준비 결과 (버전 6)

2026-09-29 `pubspec.yaml`을 `1.0.0+6`으로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 5 기록](RELEASE_AAB_1.0.0_5.md)을 본다. 버전 5 이후 변경은 다음과 같다.

- 초대 링크로 설치하면 초대코드 자동 입력(Play Install Referrer), 궁합 공유에 설치 링크(`306e1db`)
- 이용 통계(Google Analytics for Firebase), 설정 '이용 통계 보내기' 스위치, 개인정보처리방침 7조 개정(`ba13259`)
- 데이터 보안 신고 6종 → 9종(`3fbf408`)

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `3fbf408` + 버전 변경. 앱 소스에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `6` |
| minSdk / targetSdk | `24` / `36` |
| 크기 | 72,674,524 bytes, 약 72.7 MB |
| SHA-256 | `c997b2cce30626800b5f85401e5252673306a1041ff4a33c27e0c3cf7cb191a9` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 5와 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- `flutter analyze`, `flutter test`(1170개), 빌드, `jarsigner` 모두 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- AAB 매니페스트에 `firebase_analytics_collection_enabled`, `google_analytics_adid_collection_enabled`,
  `google_analytics_default_allow_ad_personalization_signals`, `BIND_GET_INSTALL_REFERRER_SERVICE`가 들어간 것을 확인했다.
- bundletool이 로컬에 없어 `validate`는 하지 않았다. 실제 기기 설치·실행은 하지 않았다([보류 목록](DEFERRED_CHECKS.md)).

## 비공개 테스트 트랙 반영 (2026-09-29)

- 비공개 테스트 - Alpha 트랙에서 새 버전(`releases/6`)을 만들고 위 AAB를 직접 업로드했다. 출시명 `6 (1.0.0)`.
- 출시 노트는 ko-KR 1개 언어로, 초대코드 자동 입력·궁합 공유 설치 링크·이용 통계(끌 수 있음)를 적었다.
- 검토 화면은 "출시 준비됨"이었고 지원 기기 변화는 없었다. 출시 비율은 100%다.
- 저장해서 게시 개요에 "6 (1.0.0) 전체 출시 시작"과 데이터 보안 변경, 2건이 대기 중이다(미제출).
