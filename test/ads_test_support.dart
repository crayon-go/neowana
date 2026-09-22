import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:google_mobile_ads/src/ump/user_messaging_codec.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/consent.dart';

// Both SDK channels use their installed codecs. No native SDK or HTTP is used.
class AdsMock {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final ump = MethodChannel('plugins.flutter.io/google_mobile_ads/ump',
      StandardMethodCodec(UserMessagingCodec()));
  final ads = instanceManager.channel;
  final replies = <String, FutureOr<Object?> Function(MethodCall)>{};
  final calls = <MethodCall>[];
  final unexpected = <String>[];
  bool allowed = false;
  bool formAvailable = false;

  Iterable<String> get methods => calls.map((call) => call.method);
  List<int> ids(String method) => calls
      .where((call) => call.method == method)
      .map((call) => call.arguments['adId'] as int)
      .toList();

  void install() {
    replies.addAll({
      'ConsentInformation#requestConsentInfoUpdate': (_) => null,
      'ConsentInformation#isConsentFormAvailable': (_) => formAvailable,
      'ConsentInformation#canRequestAds': (_) => allowed,
      'UserMessagingPlatform#loadAndShowConsentFormIfRequired': (_) => null,
      'UserMessagingPlatform#showPrivacyOptionsForm': (_) => null,
      '_init': (_) => null,
      'MobileAds#initialize': (_) =>
          InitializationStatus(<String, AdapterStatus>{}),
      'MobileAds#updateRequestConfiguration': (_) => null,
      'loadRewardedAd': (_) => null,
      'loadInterstitialAd': (_) => null,
      'loadBannerAd': (_) => null,
      'AdSize#getLargeAnchoredAdaptiveBannerAdSize': (_) => 90,
      'disposeAd': (_) => null,
      'showAdWithoutView': (_) => null,
    });
    for (final channel in [ump, ads]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        final reply = replies[call.method];
        if (reply == null) {
          unexpected.add('${channel.name}: ${call.method}');
          throw StateError('Unexpected SDK call: ${unexpected.last}');
        }
        return reply(call);
      });
    }
  }

  Future<void> event(int id, String name,
      [Map<String, Object?> extra = const {}]) async {
    await messenger.handlePlatformMessage(
        ads.name,
        ads.codec.encodeMethodCall(MethodCall('onAdEvent', {
          'adId': id,
          'eventName': name,
          ...extra,
        })),
        (reply) => ads.codec.decodeEnvelope(reply!));
  }

  Future<void> block(WidgetTester tester) async {
    allowed = false;
    final gathered = ConsentManager.gather();
    await tester.pump();
    await gathered;
    calls.clear();
  }

  Future<void> grant(WidgetTester tester) async {
    allowed = true;
    // Bind before consent resolves, as main does.
    await AdService.instance.init();
    final gathered = ConsentManager.gather();
    await tester.pump();
    await gathered;
    await tester.pump();
  }

  Future<void> dispose() async {
    for (final method in [
      'loadRewardedAd',
      'loadInterstitialAd',
      'loadBannerAd'
    ]) {
      for (final id in ids(method)) {
        await instanceManager.adFor(id)?.dispose();
      }
    }
    messenger.setMockMethodCallHandler(ump, null);
    messenger.setMockMethodCallHandler(ads, null);
    expect(unexpected, isEmpty);
  }
}
