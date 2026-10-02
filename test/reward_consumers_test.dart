import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:neowana/core/ad_service.dart';
import 'package:neowana/core/consent.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/detail_screen.dart';
import 'package:neowana/screens/inyeon/relation_detail_screen.dart';
import 'package:neowana/screens/tarot_screen.dart';
import 'package:neowana/widgets/relation_map.dart';
import 'package:neowana/widgets/reward_gate.dart';

import 'ads_test_support.dart';
import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final profile =
      Profile(name: 'Test', birth: DateTime(1990, 3, 22), gender: Gender.male);
  final partner = Profile(
      name: 'Partner', birth: DateTime(1993, 7, 15), gender: Gender.female);
  final date = Today.instance.date;

  Finder gate(String feature) => feature == Prefs.featureRelation
      ? find.widgetWithText(FilledButton, '광고 후 상세 해석 보기')
      : find.byType(RewardGate);

  Future<void> mount(WidgetTester tester, String feature,
      {bool failUnlock = false}) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final disk = RecordPreferencesFake({})..install();
    await Prefs.init();
    await Prefs.instance.rememberPartner(partner);
    if (failUnlock) disk.beforeWrite = (key, _) => !key.startsWith('unlock_');
    final card = SajuCard.of(partner);
    final screen = switch (feature) {
      Prefs.featureDetail =>
        DetailScreen(
          fortune: const FortuneEngine().generate(profile, date),
          profile: profile,
        ),
      Prefs.featureCompat => CompatScreen(profile: profile, date: date),
      Prefs.featureTarot => TarotScreen(profile: profile),
      _ => RelationDetailScreen(
          me: profile,
          date: date,
          node: MapNode(
            id: 'mock-relation',
            name: partner.name,
            card: card,
            relation: dailyRelationOf(
                me: SajuCard.of(profile),
                other: card,
                pairKey: 'mock-relation',
                date: date),
          )),
    };
    await tester.pumpWidget(MaterialApp(theme: AppTheme.build(), home: screen));
    if (feature == Prefs.featureCompat) {
      await tester.tap(find.text(partner.name));
      await tester.pump();
    }
    if (feature == Prefs.featureTarot) {
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('✦').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
      }
    }
    await tester.scrollUntilVisible(gate(feature), 400,
        scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(gate(feature), findsOneWidget);
  }

  for (final feature in [
    Prefs.featureDetail,
    Prefs.featureCompat,
    Prefs.featureTarot
  ]) {
    testWidgets(
        '$feature reports unlock storage failure without an unhandled error',
        (tester) async {
      final mock = AdsMock()..install();
      addTearDown(mock.dispose);
      await mock.block(tester);
      await mount(tester, feature, failUnlock: true);
      tester.widget<RewardGate>(find.byType(RewardGate)).onUnlock();
      await tester.pumpAndSettle();
      expect(Prefs.instance.isUnlocked(feature, date), isFalse);
      expect(find.textContaining('상태를 저장하지 못했어요'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('disposed detail screen ignores late earned completion',
      (tester) async {
    final mock = AdsMock()..install();
    addTearDown(mock.dispose);
    await mock.block(tester);
    await mock.grant(tester);
    final id = mock.ids('loadRewardedAd').single;
    await mock.event(id, 'onAdLoaded', {'responseInfo': null});
    await mount(tester, Prefs.featureDetail);
    tester.widget<RewardGate>(find.byType(RewardGate)).onUnlock();
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await mock.event(id, 'onRewardedAdUserEarnedReward',
        {'rewardItem': RewardItem(1, 'late')});
    await mock.event(id, 'onAdDismissedFullScreenContent');
    await tester.pump();
    expect(Prefs.instance.isUnlocked(Prefs.featureDetail, date), isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final feature in [
    Prefs.featureDetail,
    Prefs.featureCompat,
    Prefs.featureTarot,
    Prefs.featureRelation
  ]) {
    for (final outcome in [
      'canceled',
      'earned',
      'unavailable',
      'consentPending',
      'revoked',
      'failed'
    ]) {
      testWidgets('$feature actual reward callback: $outcome', (tester) async {
        final mock = AdsMock()..install();
        addTearDown(mock.dispose);
        await mock.block(tester);
        final consent = Completer<Object?>();
        Future<void>? pendingConsent;
        if (outcome == 'consentPending') {
          mock.replies['ConsentInformation#requestConsentInfoUpdate'] =
              (_) => consent.future;
          pendingConsent = ConsentManager.gather();
          await tester.pump();
        } else {
          await mock.grant(tester);
        }
        final unavailable =
            outcome == 'unavailable' || outcome == 'consentPending';
        int? id;
        if (!unavailable) {
          id = mock.ids('loadRewardedAd').single;
          await mock.event(id, 'onAdLoaded', {'responseInfo': null});
        }
        await mount(tester, feature);
        expect(AdService.instance.isRewardedReady, !unavailable);
        if (feature == Prefs.featureDetail ||
            feature == Prefs.featureRelation) {
          // Representative user interaction, twice before the disabled-button rebuild.
          final button = feature == Prefs.featureRelation
              ? gate(feature)
              : find.widgetWithText(FilledButton, '광고 보고 열기');
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.tap(button);
        } else {
          // Invoke each real screen callback twice, not a synthetic consumer.
          final callback =
              tester.widget<RewardGate>(find.byType(RewardGate)).onUnlock;
          callback();
          callback();
        }
        await tester.pump();
        if (!unavailable) {
          expect(mock.methods.where((m) => m == 'showAdWithoutView'),
              hasLength(1));
          expect(Prefs.instance.isUnlocked(feature, date), isFalse);
          if (feature == Prefs.featureRelation) {
            expect(
                tester
                    .widget<FilledButton>(
                        find.widgetWithText(FilledButton, '광고 확인 중'))
                    .onPressed,
                isNull);
          } else {
            expect(tester.widget<RewardGate>(find.byType(RewardGate)).loading,
                isTrue);
          }
          if (outcome == 'earned') {
            await mock.event(id!, 'onRewardedAdUserEarnedReward',
                {'rewardItem': RewardItem(1, 'test')});
            await tester.pump();
            expect(Prefs.instance.isUnlocked(feature, date), isFalse);
          }
          if (outcome == 'revoked') {
            final ad = instanceManager.adFor(id!)! as RewardedAd;
            // Even an earned event is invalidated if privacy changes before dismissal.
            await mock.event(id, 'onRewardedAdUserEarnedReward',
                {'rewardItem': RewardItem(1, 'test')});
            mock.allowed = false;
            final options = ConsentManager.showPrivacyOptions();
            await tester.pump();
            await options;
            ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
            ad.onUserEarnedRewardCallback!(ad, RewardItem(1, 'stale'));
          } else if (outcome == 'failed') {
            await mock.event(id!, 'onFailedToShowFullScreenContent',
                {'error': AdError(1, 'test', 'failed')});
          } else {
            await mock.event(id!, 'onAdDismissedFullScreenContent');
          }
          await tester.pump();
        } else {
          expect(mock.methods, isNot(contains('showAdWithoutView')));
          if (outcome == 'consentPending') {
            expect(mock.ids('loadRewardedAd'), isEmpty);
            expect(mock.ids('loadBannerAd'), isEmpty);
            expect(mock.methods, isNot(contains('MobileAds#initialize')));
            // Explicit policy: pending consent can open content without any ad.
            consent.complete();
            await tester.pump();
            await pendingConsent;
          }
        }
        final unlocked = outcome == 'earned' || unavailable;
        expect(Prefs.instance.isUnlocked(feature, date), unlocked);
        expect(gate(feature), unlocked ? findsNothing : findsOneWidget);
        expect(find.text(RewardGate.loadFailMessage),
            unavailable ? findsOneWidget : findsNothing);
        if (!unlocked) {
          if (feature == Prefs.featureRelation) {
            expect(tester.widget<FilledButton>(gate(feature)).onPressed,
                isNotNull);
            expect(find.text('광고 확인 중'), findsNothing);
          } else {
            expect(tester.widget<RewardGate>(find.byType(RewardGate)).loading,
                isFalse);
          }
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 100));
      });
    }
  }
}
