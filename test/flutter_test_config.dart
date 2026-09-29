import 'dart:async';

import 'package:neowana/core/analytics.dart';
import 'package:neowana/widgets/inyeon_sky.dart';

/// 인연 지도의 무한 애니메이션은 `pumpAndSettle`을 끝내지 못하므로 기본은 정지.
/// 움직임 자체를 보는 테스트만 켰다가 되돌린다.
/// 이용 통계는 플랫폼 채널로 나가지 않게 기본으로 버린다.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  InyeonMotion.debugStill = true;
  Analytics.sink = (_, _) {};
  await testMain();
}
