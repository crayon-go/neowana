# Android 릴리스 AAB 준비 결과 (버전 10)

2026-10-04 `pubspec.yaml`을 `1.0.0+10`으로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 9 기록](RELEASE_AAB_1.0.0_9.md)을 본다. 버전 9 이후 변경은 다음과 같다. 서버·Firestore 규칙 변경은 없다.

**안내 마스코트(다온·초롱·연이·까치)**
- 포즈 그림 24장(`b95292e`)과 말풍선·빈 화면·오류·로딩(`c9040b5`): 홈 다온 한마디, 온보딩 초롱, 기록·주간 리포트·인연 탭의 빈 화면
- 내 사주를 장으로 다시 짬(`4910b4b`): 일간 카드 이름 칩, 01 풍경~05 오행, 장마다 다온 한마디, 다음엔 어디로
- '이 점수인 이유'(`dd71172`): 궁합은 가장 크게 움직인 항목과 항목별 펼치기·연이 한마디, 상세 운세는 구간·분야 높낮이와 정하는 방식
- 광고 잠금 안내를 초롱이 맡음(`6171fb7`): 잠긴 섹션 제목과 흐린 첫 줄 미리보기
- 온보딩 사주 미리보기와 저장 전 확인 시트(`aebd4df`)
- 마스코트 움직임 3종(`aa8904b`): 홈 다온 인사, 잠금이 열릴 때 초롱, 아주 좋은 궁합일 때 연이. 움직임 끄기면 시트를 읽지 않는다

새 그림 때문에 AAB가 커졌다(마스코트 686KB, 움직임 시트 1.3MB).

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `aa8904b` + 버전 변경. 앱 소스(`lib/`, `assets/`)에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `10` |
| 크기 | 79,571,055 bytes, 약 79.6 MB (버전 9는 77.4 MB) |
| SHA-256 | `2ed5972ebb86ed7ef6ec99d0c72ce3637d625552fcda8b75f5d130c1f35f6176` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 9와 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- 빌드와 `jarsigner`("jar verified.")는 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- `flutter test`(`inyeon_map_view_test.dart`의 macOS 골든 제외)와 `flutter analyze`는 커밋 게이트에서 종료 코드로 확인했다.
- 마스코트 화면은 단계마다 에뮬레이터에서 육안 확인했다(`generated/092~097`, 저장소 밖).
- bundletool이 로컬에 없어 `validate`는 하지 않았다.

## 스토어 그래픽

같은 묶음으로 휴대전화 스크린샷 8장과 그래픽 이미지를 마스코트가 보이게 다시 만들었다([스크린샷 기록](../store/screenshots/README.md)). 콘솔 업로드는 아직이다.
