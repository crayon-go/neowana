import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/consent.dart';
import 'package:neowana/widgets/banner_ad_slot.dart';

import 'ads_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'init is gated and single-flight; failed/stale init and config cannot enable ads',
      (tester) async {
    final mock = AdsMock()..install();
    addTearDown(mock.dispose);
    // Keep the singleton's first initialization in this isolate, independent
    // of test ordering in the consent and full-screen lifecycle suites.
    final service = AdService.instance;
    await mock.block(tester);
    mock.replies['ConsentInformation#requestConsentInfoUpdate'] =
        (_) => throw PlatformException(code: '2', message: 'update failed');
    final startup = ConsentManager.gather().then((_) => service.init());
    await tester.pump();
    await startup;
    await service.preloadRewarded();
    await service.preloadInterstitial();
    expect(await service.showRewarded(), isFalse);
    await service.maybeShowInterstitial();
    await tester.pumpWidget(const MaterialApp(home: BannerAdSlot()));
    expect(mock.methods.where((m) => !m.startsWith('ConsentInformation#')),
        isEmpty);

    mock.replies['ConsentInformation#requestConsentInfoUpdate'] = (_) => null;
    mock.replies['MobileAds#initialize'] =
        (_) => throw PlatformException(code: 'init', message: 'SDK failed');
    await mock.grant(tester);
    expect(service.requestsAllowed.value, isFalse);
    expect(mock.ids('loadRewardedAd'), isEmpty);
    expect(mock.ids('loadInterstitialAd'), isEmpty);
    expect(mock.ids('loadBannerAd'), isEmpty);
    mock.calls.clear();
    final initialized = Completer<Object?>();
    mock.replies['MobileAds#initialize'] = (_) => initialized.future;
    final first = service.init();
    expect(identical(first, service.init()), isTrue);
    await tester.pump();
    expect(
        mock.methods.where((m) => m == 'MobileAds#initialize'), hasLength(1));
    expect(mock.ids('loadRewardedAd'), isEmpty);

    final privacy = Completer<Object?>();
    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] =
        (_) => privacy.future;
    final pendingOptions = ConsentManager.showPrivacyOptions();
    initialized.complete(InitializationStatus(<String, AdapterStatus>{}));
    await tester.pump();
    await first;
    expect(service.requestsAllowed.value, isFalse);
    expect(
        mock.methods, isNot(contains('MobileAds#updateRequestConfiguration')));
    expect(mock.ids('loadBannerAd'), isEmpty);

    mock.replies['MobileAds#updateRequestConfiguration'] =
        (_) => throw PlatformException(code: 'config', message: 'failed');
    privacy.complete();
    await tester.pump();
    await pendingOptions;
    expect(service.requestsAllowed.value, isFalse);
    expect(mock.ids('loadRewardedAd'), isEmpty);
    final config = Completer<Object?>();
    var configurations = 0;
    mock.replies['MobileAds#updateRequestConfiguration'] = (_) {
      configurations++;
      return configurations == 1 ? config.future : null;
    };
    final initialization = service.init();
    await tester.pump();
    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] = (_) => null;
    final options = ConsentManager.showPrivacyOptions();
    await tester.pump();
    await options;
    expect(ConsentManager.canRequestAds.value, isTrue);
    expect(service.requestsAllowed.value, isFalse);
    expect(mock.ids('loadRewardedAd'), isEmpty);
    config.complete();
    await tester.pump();
    await initialization;
    expect(configurations, 2);
    expect(service.requestsAllowed.value, isTrue);
    expect(mock.ids('loadRewardedAd'), hasLength(1));
    expect(mock.ids('loadInterstitialAd'), hasLength(1));
    expect(mock.ids('loadBannerAd'), hasLength(1));
    expect(
        mock.methods.where((m) => m == 'MobileAds#initialize'), hasLength(1));
    await service.init();
    await service.init();
    expect(mock.ids('loadRewardedAd'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });
}
