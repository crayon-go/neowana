# Android 릴리스 AAB 준비 결과 (버전 11)

2026-10-04 `pubspec.yaml`을 `1.0.0+11`로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 10 기록](RELEASE_AAB_1.0.0_10.md)을 본다. 버전 10은 같은 날 13:59 제출(제출 14)이 "출시됨"이 됐다. 버전 10 이후 변경은 다음과 같다. 서버·Firestore 규칙 변경은 없다.

**시주 계산 기준 변경**(`a6accc3`, `968680c`)
- 일주·시주를 동경 127.5도 시각으로 계산한다(지금 표준시 −30분, 1954~1961년 보정 없음, 서머타임 기간 −1시간 더). 자시는 23:30부터, 9시 3분은 진시(壬辰).
- 시간 경계 30분 안에 태어난 사용자의 시주와 23:00~23:29 출생의 일주가 바뀐다. 운세·타로·신년운세 시드는 보정 전 칸(`Profile.hourSeedBlock`) 그대로라 오늘 점수는 바뀌지 않는다.
- 친구에게 보이는 사주 카드는 세션의 카드 자동 수리(`cardNeedsRepair`)로 새 계산에 맞춰진다. 버전 10 이하 기기가 같은 계정에서 다시 저장하면 이전 계산으로 되돌아갈 수 있다.
- 내 사주 '계산 기준'에 보정 시각을, 생일 입력에 30분 보정 안내를 밝혔다.

**그 밖**
- 상세 운세·궁합 점수 설명에 '점수가 말해 주지 않는 것'(`c5917c8`)
- 초대코드 오류·프로필 오류 화면은 초롱, 인연 상세 잠금은 초롱 잠금 안내(`8fa7b76`)

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `8fa7b76` + 버전 변경. 앱 소스에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `11` |
| 크기 | 79,654,558 bytes, 약 79.7 MB (버전 10은 79.6 MB) |
| SHA-256 | `224b62ce297109ceddd9fa175982ec0c5c23accbdeba396c57a278706495fa29` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 10과 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- 빌드와 `jarsigner`("jar verified.")는 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- `flutter test`(`inyeon_map_view_test.dart`의 macOS 골든 제외) 1397개와 `flutter analyze`는 커밋 게이트에서 종료 코드로 확인했다.
- 내 사주 계산 기준·생일 시간 선택·상세 운세 점수 설명·인연 상세 잠금·프로필 오류/충돌은 에뮬레이터에서, 초대코드 오류 말풍선은 위젯 렌더로 확인했다(`generated/099_finish`, 저장소 밖).
- bundletool이 로컬에 없어 `validate`는 하지 않았다.

## 비공개 테스트 트랙 반영 (2026-10-04)

- 사용자 요청("다음 단계 진행")으로 비공개 테스트 - Alpha 트랙에 새 버전(`releases/11`)을 만들고 위 AAB를 직접 업로드했다. 출시명 `11 (1.0.0)`.
- 출시 노트(ko-KR)에는 시주 30분 보정, 계산 시각 안내, 점수가 말해 주지 않는 것, 초롱 안내 확대를 적었다.
- 검토 화면은 "출시 준비됨"이었다. 지원 기기 변화 없음, 신규 설치 크기 23.1MB(+8.41KB), 다운로드 시간 13초(변화 없음).
- 저장했고 게시 개요 대기는 "11 (1.0.0) 전체 출시 시작" 1건이다. **제출은 하지 않았다.**
