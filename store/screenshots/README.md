# 스토어 스크린샷

2026-09-23에 현재 제품 Flutter 위젯과 합성 데이터로 새로 생성한 8장이다. 예전 장식형 지도 이미지를 교체했다. 실제 Android 기기 촬영본이나 실기기 검증 결과로 표시하지 않는다. Play Console 업로드는 하지 않았다.

2026-09-26: 인연 탭이 앱 공통 어두운 테마로 바뀌어(PR #3) `01`~`03`을 같은 절차로 다시 만들었다. `04`~`08`도 함께 다시 생성해 비교했으나 글자 가장자리 안티앨리어싱 차이(화소 1% 미만, 최대 31/255)뿐이라 기존 파일을 유지했다. 콘솔 스토어 등록정보의 이미지는 아직 바꾸지 않았다.

## 파일·대체 텍스트

모두 1080×1920, RGB PNG이며 세로 비율은 9:16이다. 문구 영역은 높이 380px(약 19.8%)이다. 아래 대체 텍스트는 각 140자 이내로 준비했다.

| 파일 | 화면 | 대체 텍스트 |
| --- | --- | --- |
| `01.png` | 인연 목록 | 연결한 친구와 직접 등록한 지인 네 명을 이름과 유형으로 찾는 인연 목록 |
| `02.png` | 관계 해석 | 선택한 인연의 대화 제안, 오늘 궁합과 계산 기준을 보여주는 관계 해석 |
| `03.png` | 인연 초대 | 초대코드 복사와 보내기, 받은 코드 입력 및 공유 정보 안내 |
| `04.png` | 오늘 | 총운 점수와 한 줄 해설, 상세 운세 및 세부 운세를 보여주는 오늘 화면 |
| `05.png` | 상세 운세 | 심층 해설과 오전·오후·저녁 흐름, 피해야 할 것과 오늘의 조언 |
| `06.png` | 사주 | 생년월일과 출생 시간으로 계산한 사주 네 기둥과 오행 분포 |
| `07.png` | 타로 | 공개된 타로 세 장과 각 카드의 방향 및 해석 |
| `08.png` | 기록 | 날짜별 일기와 저장된 운세 점수, 직접 남긴 평가를 확인하고 수정하는 기록 화면 |

## 생성 근거

- `test/store_screenshots_capture_test.dart`가 실제 `RootShell`·화면 클래스를 사용한다. 별도 시안 화면을 제품 화면으로 대신하지 않았다.
- 합성 프로필은 하늘, 1990-03-22, 출생 9시이며 모든 화면에 일관되게 사용한다. 친구·지인 네 명, 일기 네 개와 `ABCDEF` 초대코드는 모두 fixture다. 실제 사용자 기록이나 운영 초대코드를 읽지 않았다.
- 날짜는 2026-09-20으로 고정하고 광고·HTTP·예상하지 못한 네이티브 호출을 차단했다. 상세 운세와 타로의 해제 상태는 메모리 fixture이며 광고 요청은 실행하지 않았다. 관계 상세의 광고 잠금 안내는 그대로 보존했다.
- 논리 화면 390×844를 3배로 렌더해 1170×2532 원본을 만들었다. OS 바가 없는 원본이므로 합성 시 crop은 0/0으로 지정하고 화면 비율을 유지했다. 스크롤 밖 내용은 캡처에 포함되지 않지만 합성 도구가 앱 화면을 추가로 잘라내지는 않는다.
- Pretendard·MaterialIcons 및 임시 Noto CJK/기호 폰트를 사용했다. 컬러 이모지는 현재 macOS 렌더러와 호환되는 호스트 Apple Color Emoji 폰트를 사용하므로 Android 기기와 모양이 다를 수 있다. 폰트 파일은 저장소나 앱에 추가하지 않았다.
- 일부 Noto 컬러 포맷은 로드돼도 누락 글자로 그려져 최종본에서 사용하지 않았다. export 전에 실제 컬러 하트가 그려지는지 검사하며, 최종 8장은 한자·기호·문구·상하단 잘림을 시각 검토했다.

## 재생성

현재 캡처 절차는 macOS 호스트 기준이다. 시스템 임시 폴더의 `opencode` 아래에 빈 `raw` 폴더와 읽기 전용 폰트 복사본 폴더를 준비한다. 폰트 폴더에는 `NotoSansCJK-Regular.ttc`, `NotoSansSymbols-Regular-Subsetted.ttf`, `Apple Color Emoji.ttc`가 필요하다. 시스템 폰트 파일을 Git에 넣지 않는다.

```sh
flutter test --no-pub \
  --dart-define=EXPORT_STORE_SCREENSHOTS=true \
  --dart-define=STORE_SCREENSHOT_DIR="${TMPDIR%/}/opencode/store-capture/raw" \
  --dart-define=STORE_SCREENSHOT_FONT_DIR="${TMPDIR%/}/opencode/store-capture/fonts" \
  test/store_screenshots_capture_test.dart

python3 tool/make_screenshots.py \
  --source-dir "${TMPDIR%/}/opencode/store-capture/raw" \
  --output-dir "${TMPDIR%/}/opencode/store-capture/composed" \
  --crop-top 0 --crop-bottom 0
```

캡처는 기존 원본 덮어쓰기를 거부한다. 후보 이미지를 먼저 검토한 뒤 출력 경로를 `store/screenshots`로 지정해 교체한다. 기본 Flutter 테스트 실행은 파일을 만들거나 외부 폰트를 요구하지 않는다. 기존 golden과 단계별 시안은 변경하지 않는다.

검증: 관련 Flutter 검사 26개, 이미지 생성기 검사 9개 및 정적 분석 통과. 최종 8장 파일의 규격·모드·용량과 검토 후보와의 일치를 확인했다. 실제 휴대폰 검증은 [보류 목록](../../docs/DEFERRED_CHECKS.md)대로 사용자 요청 시 재개한다.
