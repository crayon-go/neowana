import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/consent.dart';
import 'package:neowana/widgets/banner_ad_slot.dart';

import 'ads_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AdsMock mock;
  setUp(() => mock = AdsMock()..install());
  tearDown(() => mock.dispose());

  Future<void> expectBlocked(WidgetTester tester) async {
    expect(ConsentManager.canRequestAds.value, isFalse);
    final start = mock.calls.length;
    final service = AdService.instance;
    await service.init();
    await service.preloadRewarded();
    await service.preloadInterstitial();
    expect(await service.showRewarded(), isFalse);
    for (var i = 0; i < 3; i++) {
      await service.maybeShowInterstitial();
    }
    await tester.pumpWidget(const MaterialApp(home: BannerAdSlot()));
    expect(mock.calls.skip(start), isEmpty);
  }

  testWidgets('canRequestAds false blocks every entry point', (tester) async {
    await mock.block(tester);
    await expectBlocked(tester);
    await tester.pumpWidget(const SizedBox());
  });

  for (final method in [
    'ConsentInformation#requestConsentInfoUpdate',
    'ConsentInformation#isConsentFormAvailable',
    'UserMessagingPlatform#loadAndShowConsentFormIfRequired',
    'ConsentInformation#canRequestAds',
  ]) {
    testWidgets('$method error fails closed even with cached permission',
        (tester) async {
      await mock.block(tester);
      mock.allowed = true;
      mock.formAvailable = true;
      mock.replies[method] =
          (_) => throw PlatformException(code: '2', message: 'test error');
      final gathered = ConsentManager.gather();
      await tester.pump();
      await gathered;
      await expectBlocked(tester);
      expect(mock.ids('loadRewardedAd'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final method in [
    'ConsentInformation#requestConsentInfoUpdate',
    'UserMessagingPlatform#loadAndShowConsentFormIfRequired',
    'ConsentInformation#canRequestAds',
  ]) {
    testWidgets('$method timeout keeps ads blocked; late completion can grant',
        (tester) async {
      await mock.block(tester);
      mock.allowed = true;
      mock.formAvailable = true;
      final pending = Completer<Object?>();
      mock.replies[method] = (_) => pending.future;
      var complete = false;
      final gathered = ConsentManager.gather();
      expect(identical(gathered, ConsentManager.gather()), isTrue);
      gathered.then((_) => complete = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 7999));
      expect(complete, isFalse);
      await expectBlocked(tester);
      await tester.pump(const Duration(milliseconds: 1));
      expect(complete, isTrue);
      await expectBlocked(tester);
      if (method == 'UserMessagingPlatform#loadAndShowConsentFormIfRequired') {
        expect(identical(gathered, ConsentManager.gather()), isTrue);
      }
      expect(mock.methods.where((m) => m == method), hasLength(1));
      pending
          .complete(method == 'ConsentInformation#canRequestAds' ? true : null);
      await tester.pump();
      expect(ConsentManager.canRequestAds.value, isTrue);
      expect(AdService.instance.requestsAllowed.value, isTrue);
      expect(mock.ids('loadRewardedAd'), hasLength(1));
      expect(mock.ids('loadInterstitialAd'), hasLength(1));
      expect(mock.ids('loadBannerAd'), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
      'privacy supersedes pending evaluation and deduplicates queued forms',
      (tester) async {
    await mock.block(tester);
    final evaluation = Completer<Object?>();
    mock.replies['ConsentInformation#canRequestAds'] = (_) => evaluation.future;
    final gathered = ConsentManager.gather();
    await tester.pump();
    final privacy = Completer<Object?>();
    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] =
        (_) => privacy.future;
    final options = ConsentManager.showPrivacyOptions();
    expect(identical(options, ConsentManager.showPrivacyOptions()), isTrue);
    expect(identical(options, ConsentManager.gather()), isTrue);
    await tester.pump(const Duration(seconds: 8));
    await options;
    await expectBlocked(tester);
    evaluation.complete(true);
    await tester.pump();
    await gathered;
    expect(ConsentManager.canRequestAds.value, isFalse);
    expect(
        mock.methods
            .where((m) => m == 'UserMessagingPlatform#showPrivacyOptionsForm'),
        hasLength(1));
    mock.replies['ConsentInformation#canRequestAds'] = (_) => false;
    privacy.complete();
    await tester.pump();
    await expectBlocked(tester);
    await tester.pumpWidget(const SizedBox());
  });

  for (final method in [
    'ConsentInformation#requestConsentInfoUpdate',
    'ConsentInformation#isConsentFormAvailable',
    'ConsentInformation#canRequestAds',
  ]) {
    testWidgets(
        'privacy bypasses missing $method callback, ignores its late result',
        (tester) async {
      await mock.block(tester);
      final stalled = Completer<Object?>();
      mock.replies[method] = (_) => stalled.future;
      final gathered = ConsentManager.gather();
      await tester.pump();
      await tester.pump(const Duration(seconds: 8));
      await gathered;
      mock.replies['ConsentInformation#canRequestAds'] = (_) => false;
      final options = ConsentManager.showPrivacyOptions();
      await tester.pump();
      await options;
      expect(
          mock.methods.where(
              (m) => m == 'UserMessagingPlatform#showPrivacyOptionsForm'),
          hasLength(1));
      expect(stalled.isCompleted, isFalse);
      await expectBlocked(tester);
      // Completing the superseded SDK request cannot show another form or grant.
      stalled.complete(method == 'ConsentInformation#requestConsentInfoUpdate'
          ? null
          : true);
      await tester.pump();
      await expectBlocked(tester);
      expect(
          mock.methods,
          isNot(contains(
              'UserMessagingPlatform#loadAndShowConsentFormIfRequired')));
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final privacy in [false, true]) {
    testWidgets(
        '${privacy ? 'privacy' : 'gather'} query timeout allows explicit retry without stale approval',
        (tester) async {
      await mock.block(tester);
      final stalled = Completer<Object?>();
      mock.replies['ConsentInformation#canRequestAds'] = (_) => stalled.future;
      Future<void> request() => privacy
          ? ConsentManager.showPrivacyOptions()
          : ConsentManager.gather();
      final first = request();
      await tester.pump();
      await tester.pump(const Duration(seconds: 8));
      await first;
      mock.replies['ConsentInformation#canRequestAds'] = (_) => false;
      final retry = request();
      expect(identical(first, retry), isFalse);
      await tester.pump();
      await retry;
      expect(mock.methods.where((m) => m == 'ConsentInformation#canRequestAds'),
          hasLength(2));
      stalled.complete(true);
      await tester.pump();
      await expectBlocked(tester);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
      'privacy queued behind a real form cannot overlap it, resumes on its late dismissal',
      (tester) async {
    await mock.block(tester);
    mock.formAvailable = true;
    final form = Completer<Object?>();
    mock.replies['UserMessagingPlatform#loadAndShowConsentFormIfRequired'] =
        (_) => form.future;
    final gathered = ConsentManager.gather();
    await tester.pump();
    final options = ConsentManager.showPrivacyOptions();
    await tester.pump(const Duration(seconds: 24));
    await gathered;
    await options;
    expect(identical(options, ConsentManager.showPrivacyOptions()), isTrue);
    expect(mock.methods,
        isNot(contains('UserMessagingPlatform#showPrivacyOptionsForm')));
    await expectBlocked(tester);
    form.complete();
    await tester.pump();
    expect(
        mock.methods
            .where((m) => m == 'UserMessagingPlatform#showPrivacyOptionsForm'),
        hasLength(1));
    await expectBlocked(tester);
    final retry = ConsentManager.showPrivacyOptions();
    expect(identical(options, retry), isFalse);
    await tester.pump();
    await retry;
    expect(
        mock.methods
            .where((m) => m == 'UserMessagingPlatform#showPrivacyOptionsForm'),
        hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'late form dismissal followed by a stalled query still permits privacy retry',
      (tester) async {
    await mock.block(tester);
    final form = Completer<Object?>();
    final evaluation = Completer<Object?>();
    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] =
        (_) => form.future;
    mock.replies['ConsentInformation#canRequestAds'] = (_) => evaluation.future;
    final options = ConsentManager.showPrivacyOptions();
    await tester.pump(const Duration(seconds: 8));
    await options;
    expect(identical(options, ConsentManager.showPrivacyOptions()), isTrue);
    form.complete();
    await tester.pump();
    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] = (_) => null;
    mock.replies['ConsentInformation#canRequestAds'] = (_) => false;
    final retry = ConsentManager.showPrivacyOptions();
    expect(identical(options, retry), isFalse);
    await tester.pump();
    await retry;
    expect(
        mock.methods
            .where((m) => m == 'UserMessagingPlatform#showPrivacyOptionsForm'),
        hasLength(2));
    evaluation.complete(true);
    await tester.pump();
    await expectBlocked(tester);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'privacy blocks immediately, drops stale ads, rebuilds banner only after approval',
      (tester) async {
    await mock.block(tester);
    await mock.grant(tester);
    await tester.pumpWidget(const MaterialApp(home: BannerAdSlot()));
    await tester.pump();
    final oldReward =
        instanceManager.adFor(mock.ids('loadRewardedAd').single)! as RewardedAd;
    final oldInterstitial = instanceManager
        .adFor(mock.ids('loadInterstitialAd').single)! as InterstitialAd;
    final oldBanner =
        instanceManager.adFor(mock.ids('loadBannerAd').single)! as BannerAd;
    final pending = Completer<Object?>();
    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] =
        (_) => pending.future;
    final options = ConsentManager.showPrivacyOptions();
    expect(AdService.instance.requestsAllowed.value, isFalse);
    expect(instanceManager.adIdFor(oldBanner), isNull);
    await tester.pump();
    expect(find.byType(AdWidget), findsNothing);
    await expectBlocked(tester);
    pending.complete(FormError(errorCode: 2, message: 'privacy failed'));
    await tester.pump();
    await options;
    await expectBlocked(tester);

    mock.replies['UserMessagingPlatform#showPrivacyOptionsForm'] = (_) => null;
    final approved = ConsentManager.showPrivacyOptions();
    await tester.pump();
    await approved;
    expect(mock.ids('loadBannerAd'), hasLength(2));
    expect(mock.ids('loadRewardedAd'), hasLength(2));
    oldReward.rewardedAdLoadCallback.onAdLoaded(oldReward);
    oldInterstitial.adLoadCallback.onAdLoaded(oldInterstitial);
    oldBanner.listener.onAdLoaded!(oldBanner);
    oldReward.rewardedAdLoadCallback
        .onAdFailedToLoad(LoadAdError(1, 'test', 'stale', null));
    oldInterstitial.adLoadCallback
        .onAdFailedToLoad(LoadAdError(1, 'test', 'stale', null));
    await tester.pump();
    expect(instanceManager.adIdFor(oldReward), isNull);
    expect(instanceManager.adIdFor(oldInterstitial), isNull);
    expect(AdService.instance.isRewardedReady, isFalse);
    await AdService.instance.preloadRewarded();
    await AdService.instance.preloadInterstitial();
    expect(mock.ids('loadRewardedAd'), hasLength(2));
    expect(mock.ids('loadInterstitialAd'), hasLength(2));
    final newBanner =
        instanceManager.adFor(mock.ids('loadBannerAd').last)! as BannerAd;
    // Verify state via callback without building a native platform view.
    newBanner.listener.onAdLoaded!(newBanner);
    final revoke = ConsentManager.showPrivacyOptions();
    mock.allowed = false;
    await tester.pump();
    await revoke;
    expect(instanceManager.adIdFor(newBanner), isNull);
    expect(find.byType(AdWidget), findsNothing);
    await expectBlocked(tester);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pending adaptive size cannot request a banner after revocation',
      (tester) async {
    await mock.block(tester);
    await mock.grant(tester);
    final size = Completer<Object?>();
    mock.replies['AdSize#getLargeAnchoredAdaptiveBannerAdSize'] =
        (_) => size.future;
    await tester.pumpWidget(const MaterialApp(home: BannerAdSlot()));
    final options = ConsentManager.showPrivacyOptions();
    mock.allowed = false;
    await tester.pump();
    await options;
    size.complete(90);
    await tester.pump();
    expect(mock.ids('loadBannerAd'), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
