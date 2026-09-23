# Firebase 운영 반영 결과

대상은 `neowana-2b09b`, 서울 `asia-northeast3`이다. 사용자가 API·권한·보강 규칙·삭제 Functions·재시도·TTL·모니터링의 운영 변경을 승인했다. 앱 이용자는 본인과 테스터로 한정하며 일반 출시·iOS 배포는 포함하지 않는다.

## 반영 범위

| 항목 | 확인 결과 |
| --- | --- |
| 결제 | 활성, KRW. 사용자가 설정한 예산 알림은 변경·중복 생성하지 않음 |
| 보안 규칙 | 검증한 `firestore.rules`와 운영 source가 바이트 단위로 일치 |
| 규칙 release | `projects/neowana-2b09b/rulesets/b8596af9-ffa0-41aa-b99b-b1a92a4f997c`, 갱신 `2026-09-22T05:23:38.926934Z` |
| 규칙 SHA-256 | `e323791d1676f0755b5aef3911b50e60a6df0950ff2e9fad84c1660f2bbf4fd9` |
| 서버 | Node 22, 2nd gen, `account-deletion` codebase의 함수 3개 모두 ACTIVE |
| 재시도 | `every 15 minutes`, `Asia/Seoul` Scheduler ENABLED, 전용 계정 OIDC 및 실제 실행 성공 상태 확인 |
| TTL | `accountDeletionJobs.expiresAt` ACTIVE. 코드는 완료 시각 +30일을 쓰며 미완료 job에는 만료값을 쓰지 않음 |
| 배포 이미지 | 서울 `gcf-artifacts`의 7일 초과 이미지 정리 정책 활성 |
| 오류 탐지 | `Neowana account deletion failures` 정책 ENABLED. 사용자 지정 이메일 채널 연결·활성 확인, 실제 수신은 미검증 |

### 함수 설정

모든 함수의 최소 인스턴스는 0, CPU는 1이다. 최대 인스턴스 제한과 예산 알림은 비용의 절대 상한이 아니다.

| 함수 | 메모리 | 최대 인스턴스 | 인스턴스당 동시 요청 | 호출 권한 |
| --- | --- | --- | --- | --- |
| `requestAccountDeletion` | 256MiB | 2 | 4 | 공개 진입점, handler에서 Firebase Auth·UID·재인증 검증 |
| `processAccountDeletion` | 256MiB | 2 | 4 | 전용 계정, Firestore Eventarc trigger 및 실패 재시도 |
| `retryAccountDeletions` | 512MiB | 1 | 1 | 전용 계정, Scheduler OIDC |

실행 계정은 `neowana-deletion@neowana-2b09b.iam.gserviceaccount.com`이다. 사용자 관리 비밀 키를 만들지 않았다. 프로젝트 custom role `accountDeletionRuntime`에는 다음 권한만 정의했다.

- `datastore.databases.get`
- `datastore.entities.create`, `delete`, `get`, `list`, `update`
- `firebaseauth.users.get`, `delete`
- `resourcemanager.projects.get`

추가로 전용 계정에 Eventarc event receiver와 worker/retry 서비스의 Run invoker를 부여했다. 런타임 계정에 Editor/Owner를 부여하지 않았다. 기본 Compute 빌드 계정에는 소스 버킷 읽기·배포 이미지 저장소 쓰기·빌드 로그 쓰기를 부여하고, 자동 생성 과정에서 붙은 Editor 및 프로젝트 범위 Run invoker/Eventarc receiver를 제거했다. 사용 중인 App Engine 서비스가 없음을 확인하고 기본 App Engine 계정의 자동 Editor도 제거했다. Google 관리 서비스 에이전트의 표준 역할과 기존 Firebase 관리 계정의 역할은 보존했다.

## 검증과 한계

- 배포 전 서버 구문 및 단위 테스트 30개, 격리된 규칙 검사 327개와 대상 가드 33개 통과. predeploy 검사도 매 배포 시 실행됐다.
- 실제 규칙 release를 재조회해 검증한 파일과 일치하며 조회 중 변경되지 않았음을 확인했다. 운영 사용자 데이터로 공격을 재현하지 않았다.
- 3개 함수의 상태, 실행 계정, 최소/최대 인스턴스, worker/retry 비공개 호출 정책을 API metadata로 확인했다.
- 자격정보와 대상 UID 없이 callable에 빈 요청을 보내 HTTP 401 `UNAUTHENTICATED` 거부를 확인했다. 인증된 삭제 요청을 접수하거나 시험 계정을 생성하지 않았다.

위 항목은 초기 배포 검증 범위다. 이후 별도 사용자 승인을 받은 [실제 삭제 E2E](PRODUCTION_E2E_2026-09-22.md)에서 새 시험 계정 2개와 시험 문서 208개를 생성·정리했고, 다른 시험 계정 보존과 잔여 토큰 재생성 차단을 확인했다. 기존 계정을 대상으로 시험하지 않았다.
- 함수 환경변수 이름을 확인했으며 AWS·Azure·모델 제공자 키를 배포하지 않았다. 비밀 값은 기록하지 않았다.
- TTL과 이미지 정리 정책의 활성 상태를 확인했지만 실제 만료 데이터 삭제를 강제로 시험하지 않았다.
- 최초 확인 시 실행 이력이 없었으나 최종 조회에서 Scheduler의 `lastAttemptTime=2026-09-22T05:44:00.822897Z`, 성공 상태(code 0의 기본값), 다음 실행 시각 `2026-09-22T05:59:00.734902Z`를 확인했다. 이는 스케줄 전달 성공이며 실제 계정 삭제 완료를 증명하지 않는다.
- 오류 탐지는 해당 세 Cloud Run 서비스의 삭제 실패 marker 또는 ERROR 이상 로그를 대상으로 한다. 사용자 지정 이메일 채널 `15341305414280053393`을 정책 `3555632857675067461`에 연결하고 활성 상태·주소 일치·기존 필터 보존을 API로 확인했다. 채널은 UNVERIFIED가 아니며 별도 확인 코드를 요구하지 않았다. 공식 Monitoring v3에는 테스트 메일 발송 API가 없어 오류나 로그를 인위적으로 생성하지 않았다. 설정 완료는 실제 이메일 수신 검증과 다르며, 장기 정체 job의 무오류 지연 감지도 별도 보완 대상이다.
- 기본 빌드 계정 권한 축소 후의 재배포는 아직 수행하지 않았다. 다음 배포에서 최소 권한으로 빌드가 완료되는지 확인한다.
- App Check 강제, PITR·예약 백업·DB 삭제 보호, 공개 약관 게시, Play 업로드는 이번에 변경하지 않았다.

## 실행 중 처리한 사항

- 서비스 계정 생성 직후 IAM 반영 지연은 기존 계정/역할을 확인한 뒤 재시도했다.
- 첫 함수 동시 생성은 공용 소스 버킷 생성 경합(409)이 발생해 함수별로 순차 배포했다.
- 첫 Eventarc 설정의 서비스 에이전트 권한 전파 지연은 역할이 존재함을 확인하고 재시도해 해결했다.
- 기존 서버 함수가 없음을 확인했으며, 실패 재시도 정책 승인을 요구한 CLI에는 대상 함수 이름을 명시한 `--force`를 사용했다. 다른 함수나 사용자 데이터를 삭제하지 않았다.
- CLI가 처음 만든 이미지 보관 정책 1일은 최종적으로 7일로 조정했다.

## 소스와 후속 작업

배포 기준은 `5f015ca`의 삭제 로직과, 이 작업에서 수정한 `functions/src/index.js`의 전용 실행 계정·인스턴스 설정이다. 해당 설정과 문서 변경은 아직 커밋·push하지 않았다. 이후 반영은 기존에 선택한 PR·CI 수동 병합 절차를 따른다.

1. 실제 운영 오류 알림의 이메일 수신을 확인한다. 채널 연결은 완료했으며 예산 알림과는 별도다.
2. 본인·테스터를 최신 Android 빌드로 전환한다. 기존 버전의 직접 계정 삭제 방식은 새 규칙에 의해 거부된다.
3. 실제 서버의 전용 시험 계정 삭제 검증은 완료했다. 다음은 실제 Android 휴대폰의 네이티브 로그인·재인증·탈퇴 UI 흐름 확인이며 기존 사용자 계정을 임의 삭제하지 않는다.
4. 모니터링·실기기·공개 안내 검증이 끝난 뒤 출시 여부를 다시 판단한다. 서버 배포 완료는 일반 출시 승인이 아니다.
