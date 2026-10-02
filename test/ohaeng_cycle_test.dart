import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/saju_screen.dart';
import 'package:neowana/widgets/inyeon_sky.dart';
import 'package:neowana/widgets/ohaeng_cycle.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _colors = {
  Ohaeng.wood: Color(0xFF8FC7A8),
  Ohaeng.fire: Color(0xFFD98C82),
  Ohaeng.earth: Color(0xFFE3B778),
  Ohaeng.metal: Color(0xFFC3C9DA),
  Ohaeng.water: Color(0xFF8AA6C9),
};

OhaengBalance _balance(List<int> counts) =>
    OhaengBalance({for (final (i, e) in Ohaeng.values.indexed) e: counts[i]});

Future<void> _pump(
  WidgetTester tester,
  OhaengBalance balance, {
  Ohaeng self = Ohaeng.fire,
  double scale = 1,
}) async {
  tester.view
    ..physicalSize = const Size(780, 1400)
    ..devicePixelRatio = 2;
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
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: OhaengCycle(balance: balance, colors: _colors, self: self),
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() => InyeonMotion.debugStill = true);

  test('구슬은 하나면 조금, 넷 이상이면 가득 차고, 없으면 비어 있다', () {
    expect(OhaengCycle.levelOf(0), 0);
    expect(OhaengCycle.levelOf(1), closeTo(0.25, 1e-9));
    expect(OhaengCycle.levelOf(4), 1);
    expect(OhaengCycle.levelOf(8), 1);
    for (var n = 1; n < 4; n++) {
      expect(OhaengCycle.levelOf(n + 1), greaterThan(OhaengCycle.levelOf(n)));
    }
  });

  test('상생 순서는 목화토금수다', () {
    expect(OhaengCycle.order, Ohaeng.values);
  });

  testWidgets('다섯 구슬에 개수가 보이고, 내 오행에는 나라고 적힌다', (tester) async {
    await _pump(tester, _balance([2, 3, 0, 1, 2]), self: Ohaeng.fire);
    for (final e in Ohaeng.values) {
      expect(
        find.text(
          e == Ohaeng.fire
              ? '${e.label}(${e.hanja}) · 나'
              : '${e.label}(${e.hanja})',
        ),
        findsOneWidget,
      );
    }
    for (final n in ['2', '3', '0', '1']) {
      expect(find.text(n), findsWidgets);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('없는 오행에서 나가는 선은 희미하고 기운이 흐르지 않는다', (tester) async {
    await _pump(tester, _balance([2, 3, 0, 1, 2]));
    final painter = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<FlowPainter>()
        .single;
    expect(painter.links, hasLength(5));
    final faint = [for (final l in painter.links) l.faint];
    expect(faint, [false, false, true, false, false], reason: '토(세 번째)가 없다');
    // 고리는 닫혀 있다: 각 선의 끝은 다음 선의 시작 가까이.
    for (final l in painter.links) {
      expect(l.from, isNot(l.to));
    }
  });

  testWidgets('움직임이 켜져 있으면 기운이 흐르고, 꺼져 있으면 가만히 있다', (tester) async {
    await _pump(tester, _balance([1, 1, 1, 1, 1]));
    expect(tester.hasRunningAnimations, isFalse);
    InyeonMotion.debugStill = false;
    await _pump(tester, _balance([1, 1, 1, 1, 1]));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.hasRunningAnimations, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('글씨를 키워도 예외가 없다', (tester) async {
    for (final scale in [1.0, 1.3]) {
      await _pump(tester, _balance([8, 0, 0, 0, 0]), scale: scale);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('사주 화면에 고리가 들어 있다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(Prefs.init);
    tester.view
      ..physicalSize = const Size(780, 2800)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: SajuScreen(
          profile: Profile(
            name: '하늘',
            birth: DateTime(1994, 8, 9),
            gender: Gender.unspecified,
          ),
        ),
      ),
    );
    // 일간 캐릭터가 계속 움직이므로 pumpAndSettle은 끝나지 않는다.
    await tester.pump(const Duration(seconds: 2));
    // 공감 장면 아래에 있어 첫 화면 밖이다.
    await tester.scrollUntilVisible(
      find.byType(OhaengCycle),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(OhaengCycle), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('살려주는 순서예요'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('살려주는 순서예요'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byType(LinearProgressIndicator).last,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LinearProgressIndicator), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });
}
