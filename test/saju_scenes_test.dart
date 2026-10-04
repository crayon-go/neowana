import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/content/saju_text.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/widgets/mascot.dart';

Profile _p(DateTime birth) =>
    Profile(name: '하늘', birth: birth, gender: Gender.unspecified);

/// 열흘 연속이면 일간이 한 바퀴 돈다.
final _byGan = {
  for (var i = 0; i < 10; i++)
    SajuChart.of(_p(DateTime(2000, 1, 1 + i))).self: _p(
      DateTime(2000, 1, 1 + i),
    ),
};

void main() {
  group('공감 장면 문구', () {
    test('모든 일간·오행에 장면이 빠짐없이 있다', () {
      expect(dayGanScenes.keys.toSet(), Gan.values.toSet());
      expect(strongOhaengMoment.keys.toSet(), Ohaeng.values.toSet());
      expect(missingOhaengMoment.keys.toSet(), Ohaeng.values.toSet());
      for (final s in dayGanScenes.values) {
        expect(s.scenes, hasLength(5));
        for (final line in [...s.scenes, s.energized, s.drained, s.heard]) {
          expect(line.trim(), isNotEmpty);
        }
      }
    });

    test('같은 문장이 두 번 나오지 않는다', () {
      final all = [
        for (final s in dayGanScenes.values) ...[
          ...s.scenes,
          s.energized,
          s.drained,
          s.heard,
        ],
        ...strongOhaengMoment.values,
        ...missingOhaengMoment.values,
        balancedOhaengMoment,
      ];
      expect(all.toSet(), hasLength(all.length));
    });

    test('오행 순간 문장은 자기 오행 이름을 짚는다', () {
      for (final e in Ohaeng.values) {
        expect(strongOhaengMoment[e], contains('${e.label} 기운이 많은 티'));
        expect(missingOhaengMoment[e], contains(', ${e.label}'));
        expect(missingOhaengMoment[e], contains('비어 있는 티'));
      }
    });
  });

  group('화면', () {
    test('열흘이면 열 개 일간을 모두 만난다', () {
      expect(_byGan.keys.toSet(), Gan.values.toSet());
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('모든 일간에서 장면이 보이고 큰 글씨($scale)에도 넘치지 않는다', (tester) async {
        tester.view
          ..physicalSize = const Size(1080, 2400)
          ..devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);
        for (final MapEntry(key: gan, value: profile) in _byGan.entries) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.build(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              // 일간마다 맨 위에서 다시 연다.
              home: SajuScreen(key: ValueKey(gan), profile: profile),
            ),
          );
          // 캐릭터가 계속 움직여서 pumpAndSettle은 끝나지 않는다.
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          final s = dayGanScenes[gan]!;
          await tester.scrollUntilVisible(
            find.text('“${s.heard}”'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('이런 사람이에요', skipOffstage: false), findsOneWidget);
          for (final scene in s.scenes) {
            expect(find.text(scene, skipOffstage: false), findsOneWidget);
          }
          expect(
            find.text('“${s.heard}”', skipOffstage: false),
            findsOneWidget,
          );

          final balance = SajuChart.of(profile).elements;
          await tester.scrollUntilVisible(
            find.text('이런 순간에 티가 나요'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.text(keepWords(strongOhaengMoment[balance.strongest]!)),
            findsOneWidget,
          );
          if (balance.missing.isEmpty) {
            expect(find.text(keepWords(balancedOhaengMoment)), findsOneWidget);
          } else {
            for (final e in balance.missing) {
              expect(
                find.text(keepWords(missingOhaengMoment[e]!), skipOffstage: false),
                findsOneWidget,
              );
            }
          }
          expect(tester.takeException(), isNull, reason: '$gan');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  });
}
