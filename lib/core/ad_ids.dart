import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// 광고 단위 ID 모음.
///
/// debug 빌드에서는 반드시 Google 공식 테스트 ID를 쓴다. 실 ID로 자기 앱을
/// 직접 클릭하거나 노출시키면 무효 트래픽으로 판정되어 AdMob 계정이 정지된다.
/// 이건 경고가 아니라 실제로 흔하게 일어나는 일이고, 계정 정지는 대개 영구다.
class AdIds {
  AdIds._();

  static const bool _forceTestAds = kDebugMode;

  /// 내 기기 목록. 여기에 등록된 기기는 **실 광고 단위 ID를 그대로 쓰면서도
  /// 테스트 광고만** 받는다.
  ///
  /// 왜 필요한가:
  /// release 빌드를 내 폰에 깔아 확인하는 일은 출시 전에 반드시 하게 된다.
  /// 그때 실 광고가 노출되면 내가 만든 앱에서 내가 광고를 본 셈이 되고,
  /// 반복되면 무효 트래픽으로 잡힌다. 클릭하지 않아도 노출 자체가 지표에 남는다.
  /// 테스트 기기로 등록해두면 실 ID로 빌드해도 안전하게 확인할 수 있다.
  ///
  /// 등록 방법:
  /// 1. release 빌드를 기기에 설치하고 앱을 실행한다
  /// 2. `flutter logs` 또는 `adb logcat | grep -i "test device"` 를 본다
  /// 3. 이런 줄이 나온다 —
  ///    `Use RequestConfiguration.Builder.setTestDeviceIds(Arrays.asList("33BE2250B43518CCDA7DE426D04EE231"))`
  /// 4. 따옴표 안의 값을 아래 목록에 문자열로 추가한다
  ///
  /// 기기 ID는 앱을 지우고 다시 깔면 바뀔 수 있다. 그때는 다시 확인하면 된다.
  /// 이 값은 비밀이 아니라서 코드에 남겨도 된다.
  static const testDeviceIds = <String>[
    // 'XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX',
  ];

  // ── Google 공식 테스트 단위 ──────────────────────────────────
  static const _testBannerAndroid = 'ca-app-pub-3940256099942544/6300978111';
  static const _testBannerIos = 'ca-app-pub-3940256099942544/2934735716';
  static const _testInterstitialAndroid = 'ca-app-pub-3940256099942544/1033173712';
  static const _testInterstitialIos = 'ca-app-pub-3940256099942544/4411468910';
  static const _testRewardedAndroid = 'ca-app-pub-3940256099942544/5224354917';
  static const _testRewardedIos = 'ca-app-pub-3940256099942544/1712485313';

  // ── 실제 단위 (AdMob 콘솔 발급값) ────────────────────────────
  // Android 앱 ID: ca-app-pub-7394067648690237~7866785214
  // (앱 ID는 코드가 아니라 AndroidManifest.xml에 들어간다)
  static const _liveBannerAndroid = 'ca-app-pub-7394067648690237/2781291135';
  static const _liveInterstitialAndroid = 'ca-app-pub-7394067648690237/2403489364';
  static const _liveRewardedAndroid = 'ca-app-pub-7394067648690237/9155127794';

  // iOS 앱 ID: ca-app-pub-7394067648690237~2491545275 (AdMob '너와 나의 운세 (iOS)', 2026-10-06)
  // (앱 ID는 코드가 아니라 ios/Runner/Info.plist의 GADApplicationIdentifier에 들어간다)
  static const _liveBannerIos = 'ca-app-pub-7394067648690237/3884517991';
  static const _liveInterstitialIos = 'ca-app-pub-7394067648690237/8482238553';
  static const _liveRewardedIos = 'ca-app-pub-7394067648690237/7062090535';

  static String _pick(String testAndroid, String testIos, String liveAndroid, String liveIos) {
    final android = Platform.isAndroid;
    if (_forceTestAds) return android ? testAndroid : testIos;
    final live = android ? liveAndroid : liveIos;
    // 실 ID가 아직 없는 플랫폼은 테스트 ID로 돌린다.
    // 잘못된 ID를 넣고 릴리스하면 광고가 안 뜨는 것으로 끝나지 않고
    // AdMob 계정에 대량의 요청 오류가 기록된다.
    return live.isEmpty ? (android ? testAndroid : testIos) : live;
  }

  static String get banner =>
      _pick(_testBannerAndroid, _testBannerIos, _liveBannerAndroid, _liveBannerIos);

  static String get interstitial => _pick(
        _testInterstitialAndroid,
        _testInterstitialIos,
        _liveInterstitialAndroid,
        _liveInterstitialIos,
      );

  static String get rewarded =>
      _pick(_testRewardedAndroid, _testRewardedIos, _liveRewardedAndroid, _liveRewardedIos);
}
