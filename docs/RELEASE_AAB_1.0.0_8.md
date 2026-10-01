# Android 릴리스 AAB 준비 결과 (버전 8)

2026-10-01 `pubspec.yaml`을 `1.0.0+8`로 올려 서명 AAB를 만들었다. 이전 버전은 [버전 7 기록](RELEASE_AAB_1.0.0_7.md)을 본다. 버전 7 이후 변경은 다음과 같다. 서버·Firestore 규칙 변경은 없다.

**공유·바이럴**
- 오늘 운세·타로·띠/별자리 이미지 공유 카드, 3~6명 모임 궁합(`8265bd8`), 궁합 도전장(`18f9d78`), 신년운세(`15a8e13`)
- 친구와 연결되면 둘 다 3일 동안 광고 없이 해설을 보는 초대 이용권(`efe8238`)
- 월요일 주간 인연 리포트와 알림(`f131d1f`), 연속 방문 기념일 카드(`286795e`)

**화면·연출** (전부 움직임 끄기를 따른다)
- 인연 지도 하늘 5겹: 일진 오행 하늘 색, 성운·오로라, 방향별 분위기, 등장·눌림 반응(`e18c371`)
- 타로 메이저 아르카나 22장과 뽑는 연출·크게 보기(`d12f0c4`, `f15b357`)
- 공유 카드 7종 배경과 금빛 가루 축하 연출(`3eb6c56`)
- 홈 밤하늘·유성(5~8초)·순차 등장·탭/화면 전환(`be9680c`, `e06f7e0`)
- 광고 잠금 자물쇠 열림, 사주 오행 상생 고리, 첫 화면 오프닝(`1096027`)
- 오행 캐릭터 스프라이트 폴짝(`4678795`)

이미지·스프라이트는 힉스필드로 만들었다. 앱에 들어간 추가 자산은 WebP 약 4.5MB다(하늘 2, 타로 23, 공유 배경 7, 스프라이트 5).

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 기반 소스 | main `4678795` + 버전 변경. 앱 소스에 로컬 미커밋 변경 없음 |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `8` |
| 크기 | 76,985,737 bytes, 약 77.0 MB (버전 7은 73.0 MB) |
| SHA-256 | `89af8adf417d3e68b453a436f66bfa3a860ce4409264efeb6251b7d1ce1ab8fe` |
| 서명 | 업로드 인증서 `DF:D7:95:C0:…:22:D8:25`(버전 7과 동일) |

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

- `flutter analyze`(경고 0), `flutter test`(1327개), 빌드, `jarsigner` 모두 종료 코드 0. 비밀번호나 키 파일 내용은 출력하지 않았다.
- 에뮬레이터(프로파일 빌드)에서 홈·탭 전환·타로 뽑기·지도 성능을 확인했다. 에뮬레이터는 소프트웨어 렌더링이라 절대 프레임 수치는 참고용이다.
- 로그인이 필요한 화면(인연 지도의 실제 친구 데이터)은 운영 계정에 접속하지 않고 가짜 데이터 화면으로만 확인했다. 실기기 확인은 테스터 몫이다.
- bundletool이 로컬에 없어 `validate`는 하지 않았다.
