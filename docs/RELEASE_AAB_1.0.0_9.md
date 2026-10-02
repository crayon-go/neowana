# Android 릴리스 AAB 준비 결과 (버전 9)

2026-10-03 `pubspec.yaml`을 `1.0.0+9`로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 8 기록](RELEASE_AAB_1.0.0_8.md)을 본다. 버전 8 이후 변경은 다음과 같다. 서버·Firestore 규칙 변경은 없다.

**상황별·케이스별 공감 콘텐츠**
- 상세 운세(`f920bb9`): 오늘 이런 순간이 오면, 분야별 경우의 수(두 갈래), 오늘의 사람·잘 맞는 인연, 하면 좋은 말·아껴 둘 말, 시간대 5칸과 할 일, 작은 미션 3개(기록 탭에 남음), 내일 미리보기
- 신년운세 장면 사례(`12ac6a0`), 궁합 공감 장면·연인/친구/가족별 풀이(`dfa63f0`), 내 사주 '이런 사람이에요'(`8e3d152`), 타로 질문별 풀이·떠올릴 순간(`7e2103b`)

**고친 것**
- 신년운세 첫 카드가 왼쪽으로 쏠리던 문제(`2312641`), 같은 원인이 있던 광고 잠금 막도 함께(`f920bb9`)

기록 탭에 작은 미션 번호(`'m'`)가 새로 저장된다. 버전 8 이하 앱은 모르는 키를 지우지 않고 그대로 둔다(`RecordStore._update`).

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `7e2103b` + 버전 변경. 앱 소스에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `9` |
| 크기 | 77,364,817 bytes, 약 77.4 MB (버전 8은 77.0 MB) |
| SHA-256 | `29e6849a5f3f405a07044f63204c59f1ef9afe3c145ecdbcd5f096a0e7b80d41` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 8과 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- `flutter analyze`(경고 0), 빌드, `jarsigner` 모두 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- `flutter test`는 1371개 중 1366개 통과. 실패 5개는 `test/inyeon_map_view_test.dart`의 macOS 골든으로, 이번 변경 전 main에서도 같은 실패가 난다(CI의 Linux 골든과 별개).
- 새 화면은 위젯 테스트로 글씨 1.0·1.3배 넘침 없음을 확인했다. 에뮬레이터 육안 확인은 하지 않았다.
- bundletool이 로컬에 없어 `validate`는 하지 않았다.

## 비공개 테스트 트랙 반영 (2026-10-03)

- 비공개 테스트 - Alpha 트랙에서 새 버전(`releases/9`)을 만들고 위 AAB를 직접 업로드했다. 출시명 `9 (1.0.0)`. 버전 8은 10/2 13:09에 이미 게시돼 있었다.
- 출시 노트(ko-KR)에는 상세 운세 확장, 궁합·사주·신년운세·타로 장면, 신년운세 쏠림 수정을 적었다.
- 검토 화면은 "출시 준비됨"이었다. 지원 기기 변화 없음, 신규 설치 크기 21.1MB(+57KB), 다운로드 시간 11초(변화 없음), 업데이트 크기 5.36MB.
- 저장했고 게시 개요 대기는 "9 (1.0.0) 전체 출시 시작" 1건이다. **제출은 하지 않았다.** 데이터 보안·스토어 등록정보 변경은 없다.
