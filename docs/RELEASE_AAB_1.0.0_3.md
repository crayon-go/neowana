# Android 릴리스 AAB 준비 결과

2026-09-23 사용자에게 기존 최고 업로드 버전 코드가 2임을 확인받고 `pubspec.yaml`을 `1.0.0+3`으로 변경했다. 릴리스 AAB 생성·검증까지만 수행했으며 Play Console 업로드나 출시를 실행하지 않았다.

## 산출물

| 항목 | 확인 결과 |
| --- | --- |
| 파일 | `build/app/outputs/bundle/release/app-release.aab` |
| 패키지 | `com.mintchoco.neowana` |
| versionName / versionCode | `1.0.0` / `3` |
| minSdk / targetSdk | `24` / `36` |
| 크기 | 70,892,561 bytes, 약 70.9 MB. 사용자 다운로드 크기와는 다름 |
| 파일 수정 시각 | `2026-09-23T00:25:44.312Z` |
| SHA-256 | `d4806a6a2aa30a9c657b6f2941c467c118b4cc5169a8aa71b8339354069bfc0a` |
| debuggable / testOnly | 모두 false, manifest 기본값 포함 |
| 서명 | debug 인증서가 아닌 업로드 인증서로 서명됨 |

업로드 인증서 SHA-256:

```text
DF:D7:95:C0:C3:CC:78:E5:31:EC:7A:57:D3:B3:E6:26:DD:D0:D4:FE:8A:33:0E:37:04:1F:9C:B1:75:22:D8:25
```

이 지문은 과거 문서와 Play Console 캡처에 기록된 업로드 인증서와 일치한다. Google Play가 사용자에게 배포하는 APK의 앱 서명 인증서와는 구분한다. 현재 콘솔의 인증서 화면을 직접 조회한 것은 아니다.

## 실행·검증

```sh
GRADLE_OPTS='-Dorg.gradle.jvmargs=-Xmx3g -Dorg.gradle.workers.max=2' \
  flutter build appbundle --release --no-pub

jarsigner -verify build/app/outputs/bundle/release/app-release.aab
```

- 빌드 성공. 실제 서명을 완료했으며 비밀번호나 키 파일 내용은 출력하지 않았다.
- 공식 `google/bundletool` 릴리스 1.18.3의 `validate` 통과.
- `dump manifest`로 패키지·버전·SDK·debug/test 전용 플래그를 확인했다.
- ZIP 전체 CRC 검사 통과. 파일 SHA-256을 기록했다.
- `jarsigner`의 암호학적 서명 검증 통과. 자체 서명 인증서, 신뢰 체인·타임스탬프 부재 및 POSIX 메타데이터 관련 경고는 남았다. 이를 Play 수락 여부와 혼동하지 않는다.
- arm64-v8a 및 x86_64 라이브러리 8개의 모든 ELF LOAD 정렬이 16KiB 이상이다. `BundleConfig`의 네이티브 라이브러리 정렬도 `PAGE_ALIGNMENT_16K`다. 이는 정적 검사이며 실제 16KB 페이지 기기 실행 시험은 아니다.
- 기존 Java native access·FlutterFire Kotlin Gradle Plugin·SDK XML 경고는 빌드 성공 후에도 남아 있다.

## 승인·검증 경계

- Play Console 조회 도구가 `runtime_unavailable`로 실행되지 않아 최고 버전 코드는 사용자 확인에 근거했다. 업로드 시점에 새 번호가 선점되지 않았는지와 현재 업로드 인증서를 최종 확인한다.
- 산출물은 당시 작업 트리의 앱 소스로 만들었다. 기반 HEAD는 `5f015ca`이고, 이후 로컬 변경이 포함되어 있어 HEAD만으로 재현되는 빌드라고 주장하지 않는다. 소스·기록의 커밋/PR 정리는 별도다.
- AAB는 기기에 직접 설치하는 파일이 아니다. 이 릴리스로 APK를 생성하거나 기기에 설치·실행하지 않았으며, 보류한 실기기 검증을 재개하지 않았다.
- Play 업로드·심사·테스터 배포·일반 출시·iOS 작업·추가 커밋·push는 수행하지 않았다.
- 추후 다시 빌드하면 같은 경로가 바뀔 수 있으므로 제출 대상은 버전과 해시로 구분한다. AAB 검증 통과가 데이터 안전 신고·심사 접근·실제 사용 검증의 완료를 대신하지 않는다.
