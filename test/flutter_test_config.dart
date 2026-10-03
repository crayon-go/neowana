import 'dart:async';

import 'package:neowana/core/analytics.dart';
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/mascot.dart';
import 'package:neowana/widgets/share_frame.dart';
import 'package:neowana/widgets/sky_layers.dart';
import 'package:neowana/widgets/tarot_card_view.dart';

/// 인연 지도의 무한 애니메이션은 `pumpAndSettle`을 끝내지 못하므로 기본은 정지.
/// 움직임 자체를 보는 테스트만 켰다가 되돌린다.
/// 이용 통계는 플랫폼 채널로 나가지 않게 기본으로 버린다.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  InyeonMotion.debugStill = true;
  // 그림 디코딩은 가짜 시계를 못 넘어 테스트마다 결과가 달라진다. 그림이 필요한 테스트만 켠다.
  SkyImages.enabled = false;
  TarotArt.enabled = false;
  ShareArt.enabled = false;
  MascotArt.enabled = false;
  Analytics.sink = (_, _) {};
  await testMain();
}
