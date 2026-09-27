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

## 비공개 테스트 트랙 반영 (2026-09-26)

- PR #4 병합(`5c4bba1`) 뒤 비공개 테스트 - Alpha 트랙에서 새 버전(`releases/4`)을 만들고 위 AAB를 직접 업로드했다. 콘솔이 `4 (1.0.0)`, API 24 이상, 타깃 SDK 36으로 인식했다. 출시명 `4 (1.0.0)`, 출시 노트는 ko-KR 1개 언어다.
- 검토 화면은 "출시 준비됨"이었고 오류·경고와 지원 기기 변화(전화 12,334대 등)는 없었다. 저장해서 게시 개요에 "4 (1.0.0) 전체 출시 시작" 1건을 담았고, 사용자가 제출했다.
- 트랙 요약이 "최신 출시 버전: 4 (1.0.0)", 게시일 9월 26일 오전 8:31로 바뀐 것을 확인했다. 테스터 기기에 업데이트가 실제로 도착했는지는 확인하지 않았다.
- 같은 날 사용자 승인으로 스토어 휴대전화 스크린샷 8장을 교체·저장했다([스크린샷 기록](../store/screenshots/README.md)). 데이터 보안 신고는 변경하지 않았다. 스크린샷 변경은 같은 날 10:35 제출(제출 7)했고 2026-09-27 "출시됨"을 확인했다.

## 테스터 관리 방식 변경 (2026-09-27)

- 사용자가 Alpha 트랙 테스터를 이메일 목록(5명)에서 Google 그룹스 `ohmyneowana@googlegroups.com`으로 바꾸고 09:48에 검토 제출했다(제출 8, 검토 중). 콘솔 테스터 탭과 게시 개요 "검토 중인 변경사항"에서 확인했다.
- 승인 뒤에는 그룹 회원만 테스트에 참여할 수 있다. 이메일 목록으로만 등록된 사람은 그룹에 가입해야 계속 받을 수 있다.
- 참여 절차는 그룹 가입 → 참여 링크에서 옵트인 → Play 스토어 설치다. 대시보드 옵트인 카운터는 2/12명이다.
