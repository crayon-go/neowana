import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/seed.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/compatibility.dart';
import 'package:neowana/data/content/new_year_text.dart';
import 'package:neowana/data/fortune.dart';
import 'package:neowana/data/new_year.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/new_year_screen.dart';
import 'package:neowana/widgets/share_card.dart';
import 'package:share_plus/share_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart'
    show SharePlatform;
import 'package:shared_preferences/shared_preferences.dart';

class _SharePlatform extends SharePlatform {
  final calls = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    return const ShareResult('mock', ShareResultStatus.success);
  }
}

Profile _p(String name, DateTime birth, {int? hour}) => Profile(
  name: name,
  birth: birth,
  gender: Gender.unspecified,
  birthHour: hour,
);

void main() {
  final jisu = _p('지수', DateTime(1995, 5, 17));

  group('연주·월주', () {
    test('10월부터는 다음 해를 본다', () {
      expect(newYearOf(DateTime(2026, 9, 30)), 2026);
      expect(newYearOf(DateTime(2026, 10, 1)), 2027);
      expect(newYearOf(DateTime(2027, 1, 1)), 2027);
    });

    test('2026 병오년 붉은 말, 2027 정미년 붉은 양', () {
      expect(yearPillarOf(2026).hanja, '丙午');
      expect(yearPillarOf(2027).hanja, '丁未');
      final f = newYearFortuneOf(jisu, 2027);
      expect(f.yearName, '정미년');
      expect(f.yearNick, '붉은 양의 해');
    });

    test('월주는 절기 기준 — 2027년 1월은 아직 신축월, 2월은 임인월', () {
      expect(
        [for (var m = 1; m <= 12; m++) monthPillarOf(2027, m).hanja],
        [
          '辛丑', '壬寅', '癸卯', '甲辰', '乙巳', '丙午', //
          '丁未', '戊申', '己酉', '庚戌', '辛亥', '壬子',
        ],
      );
    });
  });

  group('십신', () {
    test('일간에서 본 천간의 자리', () {
      // 무토(戊) 기준: 무=비견 기=겁재 경=식신 신=상관 임=편재 계=정재
      // 갑=편관 을=정관 병=편인 정=정인
      expect(
        [for (final g in Gan.values) TenGod.of(Gan.mu, g).label],
        [
          '편관', '정관', '편인', '정인', '비견', //
          '겁재', '식신', '상관', '편재', '정재',
        ],
      );
      for (final me in Gan.values) {
        expect(TenGod.of(me, me), TenGod.bigyeon);
        expect(
          {for (final g in Gan.values) TenGod.of(me, g)},
          hasLength(10),
          reason: '열 천간이 열 자리에 하나씩',
        );
      }
    });
  });

  group('삼재', () {
    test('2027 미년은 해묘미생의 날삼재, 2025~2027이 한 묶음', () {
      for (final z in [Zhi.hae, Zhi.myo, Zhi.mi]) {
        expect(Samjae.of(z, Zhi.sa), Samjae.enter);
        expect(Samjae.of(z, Zhi.oh), Samjae.stay);
        expect(Samjae.of(z, Zhi.mi), Samjae.leave);
        expect(Samjae.of(z, Zhi.sin), isNull);
      }
      expect(Samjae.of(Zhi.ja, Zhi.inn), Samjae.enter, reason: '신자진생 → 인묘진년');
      expect(Samjae.of(Zhi.oh, Zhi.sul), Samjae.leave, reason: '인오술생 → 신유술년');
      expect(Samjae.of(Zhi.chuk, Zhi.ja), Samjae.stay, reason: '사유축생 → 해자축년');
      for (final me in Zhi.values) {
        final years = [for (final y in Zhi.values) Samjae.of(me, y)];
        expect(years.whereType<Samjae>(), hasLength(3), reason: '12년에 3년');
      }
    });
  });

  group('신년운세', () {
    test('돼지띠 무토 일간의 2027년 — 정인·삼합·날삼재가 근거에 그대로 나온다', () {
      final f = newYearFortuneOf(jisu, 2027);
      expect(f.myAnimal, '돼지');
      expect(f.tenGod, TenGod.jeongin);
      expect(f.zhiBond, ZhiBond.samhap);
      expect(f.samjae, Samjae.leave);
      expect(f.headline, '든든한 도움을 받는 해');
      expect(f.factors.map((x) => x.label), [
        '올해 천간 · 정인',
        '올해 지지 · 삼합',
        '삼재 · 날삼재',
      ]);
      expect(f.factors.first.text, startsWith('정화(丁火)는 내 일간 무토에게 정인(正印)이에요.'));
    });

    test('받침에 맞춰 조사를 고른다', () {
      // 정재·겁재·편재는 받침이 없어 '예요'.
      for (var y = 1960; y < 2010; y++) {
        final f = newYearFortuneOf(_p('', DateTime(y, 3, 3)), 2027);
        final text = f.factors.first.text;
        expect(text, isNot(contains('재(正財)이에요')));
        expect(text, isNot(contains('재(偏財)이에요')));
        expect(text, isNot(contains('재(劫財)이에요')));
        expect(f.factors[1].text, isNot(contains('관계이에요')));
      }
    });

    test('같은 사람·같은 해면 같고, 해가 바뀌면 달라진다', () {
      final a = newYearFortuneOf(jisu, 2027);
      final b = newYearFortuneOf(jisu, 2027);
      expect(a.total, b.total);
      expect(a.summary, b.summary);
      expect(
        [for (final m in a.months) m.score],
        [for (final m in b.months) m.score],
      );
      expect(newYearFortuneOf(jisu, 2026).pillar, isNot(a.pillar));
    });

    test('태어난 시간을 넣으면 결과에 반영된다', () {
      final base = newYearFortuneOf(jisu, 2027);
      final hours = {
        for (final h in [1, 5, 9, 13, 17, 21])
          newYearFortuneOf(
            _p('지수', DateTime(1995, 5, 17), hour: h),
            2027,
          ).months.map((m) => m.score).join(),
      };
      expect(hours.length, greaterThan(1));
      expect(hours, isNot(contains(base.months.map((m) => m.score).join())));
    });

    test('점수는 범위 안에 있고, 사람마다 고르게 퍼진다', () {
      final totals = <int>[];
      final gods = <TenGod>{};
      for (var y = 1960; y < 2010; y++) {
        for (var d = 0; d < 360; d += 45) {
          final f = newYearFortuneOf(
            _p('', DateTime(y).add(Duration(days: d))),
            2027,
          );
          totals.add(f.total);
          gods.add(f.tenGod);
          expect(f.total, inInclusiveRange(42, 96));
          expect(f.months, hasLength(12));
          for (final m in f.months) {
            expect(m.score, inInclusiveRange(40, 97));
          }
          for (final c in f.categories) {
            expect(c.score, inInclusiveRange(40, 98));
            expect(c.text, isNotEmpty);
          }
          expect(f.bestMonths, hasLength(2));
          expect(f.bestMonths, isNot(contains(f.cautionMonth)));
        }
      }
      expect(gods, hasLength(10));
      final tiers = {for (final s in totals) FortuneTier.of(s)};
      expect(tiers, containsAll(FortuneTier.values));
    });

    test('부족한 오행이 들어오면 근거에 보이고 점수를 더한다', () {
      // 불(火)이 하나도 없는 사람을 찾아 2027 정화의 해에 넣어 본다.
      for (var y = 1960; y < 2010; y++) {
        for (var d = 0; d < 360; d += 11) {
          final p = _p('', DateTime(y).add(Duration(days: d)));
          if (SajuChart.of(p).elements[Ohaeng.fire] != 0) continue;
          final f = newYearFortuneOf(p, 2027);
          final fill = f.factors.singleWhere((x) => x.label == '부족한 오행');
          expect(fill.delta, 4);
          expect(fill.text, contains('화(火)'));
          expect(f.luckyOhaeng, Ohaeng.fire);
          return;
        }
      }
      fail('화가 없는 생일을 찾지 못함');
    });

    test('공유 문구에 점수·좋은 달·설치 링크를 담고 생일은 넣지 않는다', () {
      final f = newYearFortuneOf(jisu, 2027);
      final text = newYearShareText('지수', f);
      expect(text, startsWith('지수님 2027 정미년 신년운세 ${f.total}점'));
      expect(
        text,
        contains('좋은 달은 ${f.bestMonths.map((m) => '${m.month}월').join(' · ')}'),
      );
      expect(text, contains('utm_source%3Dnewyear_share'));
      expect(text, isNot(contains('1995')));
      expect(newYearShareText(' ', f), startsWith('2027 정미년'));
    });
  });

  group('장면 사례', () {
    test('모든 십신·분야·등급에 장면이 있고, 문장이 겹치지 않는다', () {
      final all = <String>[];
      for (final god in TenGod.values) {
        expect(tenGodScenes[god], hasLength(3), reason: god.label);
        expect(monthScenes[god], hasLength(2), reason: god.label);
        expect(cautionMonthScenes[god], hasLength(2), reason: god.label);
        all
          ..addAll(tenGodScenes[god]!)
          ..addAll(monthScenes[god]!)
          ..addAll(cautionMonthScenes[god]!);
      }
      for (final group in TenGodGroup.values) {
        expect(monthThemes[group], isNotEmpty);
      }
      for (final kind in CategoryKind.values) {
        final (a, b) = yearSceneCases[kind]!;
        expect(a, isNot(b));
        for (final tier in FortuneTier.values) {
          final pool = yearCategoryScenes[kind]![tier]!;
          expect(
            pool,
            hasLength(greaterThanOrEqualTo(2)),
            reason: '$kind $tier',
          );
          for (final x in pool) {
            all.addAll([x.scene, x.a, x.b]);
          }
        }
      }
      expect(all.every((line) => line.trim().isNotEmpty), isTrue);
      expect(all.toSet(), hasLength(all.length), reason: '같은 문장이 두 곳에 있다');
    });

    test('장면은 계산 결과에 맞춰 고르고, 같은 사람·같은 해엔 같다', () {
      for (var y = 1960; y < 2010; y += 3) {
        for (var d = 0; d < 360; d += 60) {
          final p = _p('', DateTime(y).add(Duration(days: d)));
          final f = newYearFortuneOf(p, 2027);
          final again = newYearFortuneOf(p, 2027);
          expect(f.examples, tenGodScenes[f.tenGod]);
          expect(f.cautionScenes, cautionMonthScenes[f.cautionMonth.tenGod]);
          expect(f.scenes.keys, [for (final c in f.categories) c.kind]);
          for (final c in f.categories) {
            expect(
              yearCategoryScenes[c.kind]![FortuneTier.of(c.score)],
              contains(f.scenes[c.kind]),
            );
            expect(again.scenes[c.kind], f.scenes[c.kind]);
          }
          final lines = [for (final m in f.months) m.scene];
          expect(lines, [for (final m in again.months) m.scene]);
          expect(lines.toSet(), hasLength(12), reason: '한 해에 같은 달 장면이 두 번');
          for (final m in f.months) {
            expect(monthScenes[m.tenGod], contains(m.scene));
          }
        }
      }
    });
  });

  group('화면', () {
    final platform = _SharePlatform();
    final original = SharePlatform.instance;
    final logged = <String>[];

    setUpAll(() => SharePlatform.instance = platform);
    tearDownAll(() {
      SharePlatform.instance = original;
      Analytics.sink = null;
    });
    setUp(() async {
      platform.calls.clear();
      logged.clear();
      Analytics.sink = (name, params) => logged.add(
        name == 'share' ? 'share:${params['content_type']}' : name,
      );
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
    });

    Future<void> pump(
      WidgetTester tester,
      Widget home, {
      double scale = 1,
    }) async {
      tester.view
        ..physicalSize = const Size(1080, 2400)
        ..devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final scale in [1.0, 1.3]) {
      testWidgets('큰 글씨($scale)에서도 화면과 공유 카드가 넘치지 않는다', (tester) async {
        final long = _p('가나다라마바사아자차카타', DateTime(1995, 5, 17));
        await pump(
          tester,
          NewYearScreen(profile: long, date: DateTime(2026, 10, 1)),
          scale: scale,
        );
        expect(find.text('2027 신년운세'), findsOneWidget);
        // 목록이 게으르게 그려지므로 끝까지 나눠 내리며 모든 칸을 한 번씩 그린다.
        for (var i = 0; i < 20; i++) {
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -600),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.textContaining('입춘'), findsOneWidget, reason: '끝까지 내려감');

        await pump(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: NewYearShareCard(
                  name: long.name,
                  fortune: newYearFortuneOf(long, 2027),
                ),
              ),
            ),
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('근거·월별 흐름을 보이고, 공유하면 신년운세 링크가 붙는다', (tester) async {
      final f = newYearFortuneOf(jisu, 2027);
      await pump(
        tester,
        NewYearScreen(profile: jisu, date: DateTime(2026, 10, 1)),
      );
      expect(find.text('지수님의 신년운세'), findsOneWidget);
      expect(find.text(f.headline), findsOneWidget);
      expect(find.text('날삼재'), findsOneWidget);
      expect(logged, contains('new_year_open'));

      await tester.tap(find.text('신년운세 공유하기'));
      await tester.pumpAndSettle();
      expect(find.byType(NewYearShareCard), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('공유하기'));
      for (var i = 0; i < 50 && platform.calls.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(platform.calls.single.text, newYearShareText('지수', f));
      expect(platform.calls.single.files, hasLength(1));
      expect(logged, contains('share:new_year'));
      expect(find.byType(SharePreviewSheet), findsNothing);

      await tester.scrollUntilVisible(
        find.text('이 점수의 근거'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('올해 천간 · 정인'), findsOneWidget);
    });

    testWidgets('올해의 흐름·분야·월별·조심할 달에 장면이 보인다', (tester) async {
      final f = newYearFortuneOf(jisu, 2027);
      await pump(
        tester,
        NewYearScreen(profile: jisu, date: DateTime(2026, 10, 1)),
      );
      final list = find.byType(Scrollable).first;
      Future<void> see(Finder finder) async {
        await tester.scrollUntilVisible(finder, 300, scrollable: list);
        expect(finder, findsOneWidget);
      }

      await see(find.text('예를 들면 이런 일이 있어요'));
      for (final line in f.examples) {
        expect(find.text(line), findsOneWidget);
      }
      for (final c in f.categories) {
        await see(find.text(f.scenes[c.kind]!.scene));
        final (a, b) = yearSceneCases[c.kind]!;
        for (final (who, tip) in [
          (a, f.scenes[c.kind]!.a),
          (b, f.scenes[c.kind]!.b),
        ]) {
          expect(find.text('$who  $tip', findRichText: true), findsOneWidget);
        }
      }
      for (final m in f.months) {
        await see(find.text(m.scene));
      }
      await see(find.text('⚠️ ${f.cautionMonth.month}월엔 이런 일을 조심하세요'));
      for (final line in f.cautionScenes) {
        expect(find.text(line), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  });
}
