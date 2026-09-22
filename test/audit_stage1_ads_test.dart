import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/consent.dart';

import 'ads_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'reward waits for dismissal, cancellation/failure/revocation never earns',
      (tester) async {
    final mock = AdsMock()..install();
    addTearDown(mock.dispose);
    await mock.block(tester);
    await mock.grant(tester);
    final service = AdService.instance;

    Future<int> load() async {
      final id = mock.ids('loadRewardedAd').last;
      await mock.event(id, 'onAdLoaded', {'responseInfo': null});
      expect(service.isRewardedReady, isTrue);
      return id;
    }

    final earnedId = await load();
    bool? result;
    final earned = service.showRewarded()..then((value) => result = value);
    await tester.pump();
    expect(result, isNull);
    expect(await service.showRewarded(), isFalse);
    await mock.event(earnedId, 'onRewardedAdUserEarnedReward',
        {'rewardItem': RewardItem(1, 'test')});
    await tester.pump();
    expect(result, isNull);
    await mock.event(earnedId, 'onAdDismissedFullScreenContent');
    expect(await earned, isTrue);
    await tester.pump();

    final canceledId = await load();
    final canceledAd = instanceManager.adFor(canceledId)! as RewardedAd;
    final canceled = service.showRewarded();
    await tester.pump();
    await mock.event(canceledId, 'onAdDismissedFullScreenContent');
    expect(await canceled, isFalse);
    canceledAd.onUserEarnedRewardCallback!(canceledAd, RewardItem(1, 'late'));
    await tester.pump();

    final failedId = await load();
    final failed = service.showRewarded();
    await tester.pump();
    await mock.event(failedId, 'onFailedToShowFullScreenContent', {
      'error': AdError(1, 'test', 'failed'),
    });
    expect(await failed, isFalse);
    await tester.pump();

    final revokedId = await load();
    final revokedAd = instanceManager.adFor(revokedId)! as RewardedAd;
    final showReply = Completer<Object?>();
    mock.replies['showAdWithoutView'] = (_) => showReply.future;
    final revoked = service.showRewarded();
    await tester.pump();
    final options = ConsentManager.showPrivacyOptions();
    expect(service.requestsAllowed.value, isFalse);
    expect(await revoked, isFalse);
    final requests = mock.ids('loadRewardedAd').length;
    revokedAd.onUserEarnedRewardCallback!(revokedAd, RewardItem(1, 'stale'));
    revokedAd
        .fullScreenContentCallback!.onAdDismissedFullScreenContent!(revokedAd);
    expect(mock.ids('loadRewardedAd'), hasLength(requests));
    mock.allowed = false;
    await tester.pump();
    await options;
    expect(service.isRewardedReady, isFalse);
    showReply.complete();
    await tester.pump();
  });

  testWidgets('interstitial old dismissal cannot preload after privacy starts',
      (tester) async {
    final mock = AdsMock()..install();
    addTearDown(mock.dispose);
    await mock.block(tester);
    await mock.grant(tester);
    final service = AdService.instance;
    final id = mock.ids('loadInterstitialAd').single;
    await mock.event(id, 'onAdLoaded', {'responseInfo': null});
    final ad = instanceManager.adFor(id)! as InterstitialAd;
    for (var i = 0; i < 3; i++) {
      await service.maybeShowInterstitial();
    }
    expect(mock.methods.where((m) => m == 'showAdWithoutView'), hasLength(1));
    final privacy = Completer<Object?>();
    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] =
        (_) => privacy.future;
    final options = ConsentManager.showPrivacyOptions();
    expect(instanceManager.adIdFor(ad), isNull);
    ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
    await tester.pump();
    expect(mock.ids('loadInterstitialAd'), hasLength(1));
    privacy.complete();
    await tester.pump();
    await options;
    expect(mock.ids('loadInterstitialAd'), hasLength(2));
    ad.fullScreenContentCallback!.onAdFailedToShowFullScreenContent!(
        ad, AdError(1, 'test', 'stale'));
    await service.preloadInterstitial();
    expect(mock.ids('loadInterstitialAd'), hasLength(2));
  });
}
