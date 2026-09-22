import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/zodiac_engine.dart';
import 'package:neowana/screens/zodiac_screen.dart';

/// 띠·별자리 화면. 큰 카드 + 12줄 목록이 한 화면에 있어 **넘침(overflow)이
/// 나기 쉬운 구조**라 실제 폰 크기(360×800dp)로 그려보고 확인한다.
///
/// 하단 배너는 `AdService.init()`을 부르지 않으면 로드를 시작하지 않으므로
/// 테스트에서 자리를 차지하지 않는다.
void main() {
  final profile = Profile(
    name: '민수',
    birth: DateTime(1990, 3, 22), // 1990년생 말띠 · 양자리 첫날
    gender: Gender.male,
  );
  final date = DateTime(2026, 9, 9);

  setUp(ZodiacEngine.resetCache);

  Widget app() => MaterialApp(
        theme: AppTheme.build(),
        home: ZodiacScreen(profile: profile, date: date),
      );

  /// 실제 폰 크기로 띄운다. 화면 크기를 안 정하면 800×600에서 그려져
  /// 넘침 여부를 믿을 수 없다.
  Future<void> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
  }

  /// 실제로 **눈에 보이는** 곳까지 굴린다.
  ///
  /// 두 단계인 이유:
  /// - `ListView`는 게으르다. 12번째 줄은 아직 만들어지지도 않았으므로 먼저
  ///   `scrollUntilVisible`로 트리에 올린다.
  /// - 하지만 `scrollUntilVisible`은 트리에 있으면 멈춘다(화면 밖에 미리
  ///   만들어 둔 줄도 통과). 그래서 `ensureVisible`로 화면 안까지 끌어오고
  ///   `hitTestable`로 정말 눌릴 자리인지 확인한다. 이걸 빼먹으면 `tap`이
  ///   화면 밖 좌표를 눌러 **아무 일도 안 일어나는데 테스트는 초록**이 된다.
  Future<void> scrollTo(WidgetTester tester, Finder target) async {
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(target, 240,
          scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsWidgets);
  }

  testWidgets('내 띠 카드가 점수·순위와 함께 그려진다', (tester) async {
    await open(tester);
    final board = ZodiacEngine.boardOf(SignKind.animal, date);
    final mine = board.byLabel('말띠');

    expect(find.text('내 띠 · 말띠'), findsOneWidget);
    expect(
        find.textContaining('오늘 12개 중 ${board.rankOf('말띠')}위'), findsOneWidget);
    expect(find.text(mine.headline), findsWidgets);
    expect(find.text(mine.basis), findsOneWidget);
    expect(find.text('${mine.score}'), findsWidgets); // 링 안의 숫자
    expect(tester.takeException(), isNull);
  });

  /// 순위 목록의 한 줄. 이름만으로 찾으면 내 카드의 '오늘 잘 맞는 띠'까지
  /// 걸리므로 눌리는 줄(InkWell) 안쪽으로 좁힌다.
  Finder rowOf(String label) =>
      find.descendant(of: find.byType(InkWell), matching: find.text(label));

  testWidgets('순위 목록을 끝까지 스크롤할 수 있다', (tester) async {
    await open(tester);
    final board = ZodiacEngine.boardOf(SignKind.animal, date);

    await scrollTo(tester, find.text('오늘의 띠 순위'));
    // 1위와 12위가 목록 양 끝에 있다.
    await scrollTo(tester, rowOf(board.signs.first.label));
    await scrollTo(tester, rowOf(board.signs.last.label));
    await scrollTo(tester, find.textContaining('띠는 양력 연도'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('별자리로 바꾸면 내 별자리로 바뀐다', (tester) async {
    await open(tester);

    await tester.tap(find.text('별자리 운세'));
    await tester.pumpAndSettle();

    expect(find.text('내 별자리 · 양자리'), findsOneWidget);
    expect(find.text('내 띠 · 말띠'), findsNothing);
    await scrollTo(tester, find.text('오늘의 별자리 순위'));
    await scrollTo(tester, rowOf('물고기자리'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'zodiac toggle has 48px targets, selection semantics and keyboard support',
      (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await open(tester);
      for (final label in ['띠 운세', '별자리 운세']) {
        final button = find
            .ancestor(of: find.text(label), matching: find.byType(InkWell))
            .first;
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        final data = tester.getSemantics(find.text(label)).getSemanticsData();
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.flagsCollection.isSelected,
            label == '띠 운세' ? ui.Tristate.isTrue : ui.Tristate.isFalse);
      }
      Focus.of(tester.element(find.text('별자리 운세'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('내 별자리 · 양자리'), findsOneWidget);
      expect(
          tester
              .getSemantics(find.text('별자리 운세'))
              .getSemanticsData()
              .flagsCollection
              .isSelected,
          ui.Tristate.isTrue);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('다른 띠를 누르면 그 띠의 운세가 열린다', (tester) async {
    await open(tester);
    final board = ZodiacEngine.boardOf(SignKind.animal, date);
    final other = board.signs.firstWhere((s) => s.label != '말띠');

    await scrollTo(tester, rowOf(other.label));
    await tester.tap(rowOf(other.label).first);
    await tester.pumpAndSettle();

    expect(find.text(other.basis), findsOneWidget);
    expect(find.text(other.subtitle), findsWidgets);
    expect(find.text(other.advice), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
