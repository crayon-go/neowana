import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/content/compat_text.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/widgets/reward_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 궁합의 공감 장면. 해설과 같은 원칙으로 관계 값마다 고정이어야 하고,
/// 빠진 관계가 있으면 화면에서 바로 터진다.
void main() {
  Profile p(int y, int m, int d, {String name = '테스트'}) => Profile(
        name: name,
        birth: DateTime(y, m, d),
        gender: Gender.unspecified,
      );

  final date = DateTime(2026, 10, 3);

  group('오행 방향', () {
    test('25쌍 모두 방향이 정해지고, 점수용 관계와 어긋나지 않는다', () {
      for (final a in Ohaeng.values) {
        for (final b in Ohaeng.values) {
          final flow = OhaengFlow.of(a, b);
          expect(
            OhaengBond.of(a, b),
            switch (flow) {
              OhaengFlow.same => OhaengBond.same,
              OhaengFlow.theyFeedMe ||
              OhaengFlow.iFeedThem =>
                OhaengBond.generating,
              OhaengFlow.iPressThem ||
              OhaengFlow.theyPressMe =>
                OhaengBond.controlling,
            },
          );
        }
      }
    });

    test('나와 상대를 바꾸면 방향이 뒤집힌다', () {
      const mirror = {
        OhaengFlow.same: OhaengFlow.same,
        OhaengFlow.theyFeedMe: OhaengFlow.iFeedThem,
        OhaengFlow.iFeedThem: OhaengFlow.theyFeedMe,
        OhaengFlow.iPressThem: OhaengFlow.theyPressMe,
        OhaengFlow.theyPressMe: OhaengFlow.iPressThem,
      };
      for (final a in Ohaeng.values) {
        for (final b in Ohaeng.values) {
          expect(OhaengFlow.of(b, a), mirror[OhaengFlow.of(a, b)]);
        }
      }
      expect(OhaengFlow.of(Ohaeng.wood, Ohaeng.fire), OhaengFlow.iFeedThem);
      expect(OhaengFlow.of(Ohaeng.wood, Ohaeng.earth), OhaengFlow.iPressThem);
    });
  });

  group('장면 문장', () {
    test('모든 관계 값에 장면이 빠짐없이 있다', () {
      for (final f in OhaengFlow.values) {
        expect(ohaengClashScenes[f], hasLength(2), reason: '$f');
        expect(ohaengGoodScene[f], isNotNull, reason: '$f');
        expect(
          ohaengRoleLines[f]!.map((l) => l.role),
          ['연인이라면', '친구라면', '가족·동료라면'],
          reason: '$f',
        );
      }
      for (final z in ZhiBond.values) {
        expect(zhiClashScene[z], isNotNull, reason: '$z');
        expect(zhiGoodScene[z], isNotNull, reason: '$z');
      }
    });

    test('장면·화해법·관계별 문장은 비어 있지 않고 서로 겹치지 않는다', () {
      final scenes = [
        for (final l in ohaengClashScenes.values) ...l,
        ...ohaengGoodScene.values,
        ...zhiClashScene.values,
        ...zhiGoodScene.values,
      ];
      final texts = [
        for (final s in scenes) ...[s.scene, s.tip],
        for (final l in ohaengRoleLines.values) ...l.map((e) => e.text),
      ];
      for (final s in scenes) {
        expect(s.emoji, isNotEmpty);
      }
      for (final t in texts) {
        expect(t.trim(), isNotEmpty);
        expect(t, isNot(contains('  ')));
      }
      expect(texts.toSet(), hasLength(texts.length));
      expect(scenes.map((s) => s.emoji).toSet(), hasLength(scenes.length));
    });

    test('결과에는 계산된 관계의 장면이 그대로 실린다', () {
      final people = [
        for (var y = 1980; y < 2004; y++) p(y, 1 + y % 12, 1 + y % 27),
      ];
      final seenFlows = <OhaengFlow>{};
      final seenZhi = <ZhiBond>{};
      for (final a in people) {
        for (final b in people) {
          final r = compatibilityOf(me: a, partner: b, date: date);
          final flow = OhaengFlow.of(r.mine.self.ohaeng, r.theirs.self.ohaeng);
          seenFlows.add(flow);
          seenZhi.add(r.zhiBond);
          expect(r.clashScenes, [
            ...ohaengClashScenes[flow]!,
            zhiClashScene[r.zhiBond]!,
          ]);
          expect(r.goodScenes, [
            ohaengGoodScene[flow]!,
            zhiGoodScene[r.zhiBond]!,
          ]);
          expect(r.roleLines, ohaengRoleLines[flow]);
        }
      }
      expect(seenFlows, OhaengFlow.values.toSet());
      expect(seenZhi, ZhiBond.values.toSet());
    });

    test('같은 두 사람이면 날이 바뀌어도 장면은 그대로다', () {
      final a = p(1990, 3, 22);
      final b = p(1993, 7, 15);
      final first = compatibilityOf(me: a, partner: b, date: date);
      for (var i = 1; i < 10; i++) {
        final again = compatibilityOf(
          me: a,
          partner: b,
          date: date.add(Duration(days: i)),
        );
        expect(again.clashScenes, first.clashScenes);
        expect(again.goodScenes, first.goodScenes);
      }
    });
  });

  group('화면', () {
    final me = p(1990, 3, 22, name: '하늘');
    final partner = p(1993, 7, 15, name: '민지');

    Future<CompatResult> open(
      WidgetTester tester, {
      required bool unlocked,
      double scale = 1,
    }) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        await Prefs.init();
        await Prefs.instance.rememberPartner(partner);
        if (unlocked) await Prefs.instance.unlock(Prefs.featureCompat, date);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: CompatScreen(profile: me, date: date),
        ),
      );
      await tester.tap(find.text('민지'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      return compatibilityOf(me: me, partner: partner, date: date);
    }

    for (final scale in [1.0, 1.3]) {
      testWidgets('열면 장면·관계별 풀이가 보이고 큰 글씨($scale)에서도 넘치지 않는다',
          (tester) async {
        final r = await open(tester, unlocked: true, scale: scale);
        final list = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(find.text('이럴 때 부딪혀요'), 300,
            scrollable: list);
        for (final s in r.clashScenes) {
          await tester.scrollUntilVisible(find.text(s.scene), 200,
              scrollable: list);
          expect(find.text('→ ${s.tip}'), findsOneWidget);
        }
        await tester.scrollUntilVisible(find.text('이럴 때 잘 맞아요'), 200,
            scrollable: list);
        for (final s in r.goodScenes) {
          await tester.scrollUntilVisible(find.text(s.scene), 200,
              scrollable: list);
        }
        for (final l in r.roleLines) {
          await tester.scrollUntilVisible(find.text(l.text), 200,
              scrollable: list);
          expect(find.text(l.role), findsOneWidget);
        }
        expect(find.byType(CompatSceneTile), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('잠겨 있으면 장면 대신 무엇이 열리는지 알려 준다', (tester) async {
      await open(tester, unlocked: false);
      await tester.scrollUntilVisible(find.byType(RewardGate), 300,
          scrollable: find.byType(Scrollable).first);
      // 안에 있는 섹션 제목이 그대로 보이고, 나머지는 칩으로.
      final gate = find.byType(RewardGate);
      for (final title in ['이럴 때 부딪혀요', '이럴 때 잘 맞아요', '관계별로 보면']) {
        expect(find.descendant(of: gate, matching: find.text(title)),
            findsOneWidget);
      }
      expect(find.text('오행·띠 해설'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
