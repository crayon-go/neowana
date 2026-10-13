import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/data/fortune_engine.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/saju.dart';
import 'package:neowana/screens/inyeon/person_input_sheet.dart';
import 'package:neowana/screens/onboarding_screen.dart';
import 'package:neowana/widgets/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Regression tests for the data-loss and input failures found in stage 1.
// All fixtures are synthetic. No app bootstrap or remote/ad services are used.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final january31 = Profile(
    name: 'audit-user',
    birth: DateTime(2000, 1, 31),
    gender: Gender.unspecified,
  );
  final invalidLunarDay = throwsA(isA<FormatException>());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    await RecordStore.init();
  });

  test(
    'invalid lunar January 31 is rejected and legacy input can be repaired without losing its source',
    () async {
      expect(SajuChart.of(january31).solarBirth, january31.solarBirth);
      final invalid = Profile.fromJson({
        ...january31.toJson(),
        'lunar': true,
      });
      await Prefs.instance.saveProfile(january31);
      await expectLater(Prefs.instance.saveProfile(invalid), invalidLunarDay);
      expect(Prefs.instance.profile!.lunar, isFalse);
      final raw = jsonEncode(invalid.toJson());
      SharedPreferences.setMockInitialValues({'profile': raw});
      await Prefs.init();

      final restored = Prefs.instance.profile!;
      expect(restored.birth, january31.birth);
      expect(restored.lunar, isTrue);
      expect(Prefs.instance.profileError, isNotNull);
      expect(() => solarBirthOf(restored), invalidLunarDay);
      expect(() => SajuChart.of(restored), invalidLunarDay);
      await Prefs.instance.saveProfile(january31);
      expect(Prefs.instance.profileError, isNull);
      final sp = await SharedPreferences.getInstance();
      expect(sp.getString('profile_recovery_v1'), raw);
    },
  );

  testWidgets(
    'onboarding refuses to save January 31 after switching to lunar',
    (tester) async {
      var completed = false;
      await tester.pumpWidget(MaterialApp(
        home: OnboardingScreen(
          initial: january31,
          onDone: () => completed = true,
        ),
      ));
      final lunarChip = find.byWidgetPredicate(
        (widget) => widget is SegmentChip && widget.label == '\uC74C\uB825',
      );
      await tester.ensureVisible(lunarChip);
      await tester.tap(lunarChip);
      await tester.pumpAndSettle();
      final save = find.byType(FilledButton);
      await tester.scrollUntilVisible(save, 300,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      expect(tester.takeException(), isNull);
      expect(completed, isFalse);
      await Prefs.init();
      expect(Prefs.instance.profile, isNull);
    },
  );

  testWidgets(
    'person input refuses invalid lunar January 31',
    (tester) async {
      Profile? returned;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                returned = await showPersonInputSheet(
                  context,
                  initial: january31,
                );
              },
              child: const Text('Open fixture'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open fixture'));
      await tester.pumpAndSettle();
      final lunarChip = find.byWidgetPredicate(
        (widget) => widget is SegmentChip && widget.label == '\uC74C\uB825',
      );
      await tester.ensureVisible(lunarChip);
      await tester.tap(lunarChip);
      await tester.pumpAndSettle();
      final save = find.byType(FilledButton);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      expect(save.hitTestable(), findsOneWidget);

      expect(tester.takeException(), isNull);
      expect(returned, isNull);
    },
  );

  for (final field in ['h', 'd']) {
    test(
      'one malformed $field field is isolated and all raw entries survive subsequent saves',
      () async {
        const firstKey = '20260101';
        const brokenKey = '20260102';
        const lastKey = '20260103';
        const newKey = '20260104';
        final raw = jsonEncode({
          firstKey: {'h': 'yes', 'd': 'synthetic-first', 't': 80},
          brokenKey: {field: 123},
          lastKey: {'h': 'no', 'd': 'synthetic-last', 't': 60},
        });
        SharedPreferences.setMockInitialValues({'records_v1': raw});
        await RecordStore.init();
        final sp = await SharedPreferences.getInstance();

        expect(RecordStore.instance.get(firstKey)!.diary, 'synthetic-first');
        expect(RecordStore.instance.get(lastKey)!.diary, 'synthetic-last');
        expect(RecordStore.instance.get(brokenKey), isNull);
        expect(RecordStore.instance.recentDescending(), hasLength(2));
        expect(RecordStore.instance.stats.recordedDays, 2);
        expect(sp.getString('records_v1'), raw);
        expect(sp.getString('records_recovery_v1'), raw);

        await RecordStore.instance.setDiary(newKey, 'synthetic-new');
        expect(jsonDecode(sp.getString('records_v1')!), {
          ...jsonDecode(raw) as Map<String, dynamic>,
          newKey: {'d': 'synthetic-new'},
        });
        await RecordStore.init();
        expect(RecordStore.instance.get(firstKey)!.diary, 'synthetic-first');
        expect(RecordStore.instance.get(lastKey)!.diary, 'synthetic-last');
        expect(RecordStore.instance.get(newKey)!.diary, 'synthetic-new');
      },
    );
  }

  test(
    'all 91 persisted records are returned by the default query',
    () async {
      final start = DateTime(2020, 1, 1);
      final keys = List.generate(
        91,
        (index) => dayKey(start.add(Duration(days: index))),
      );
      for (final key in keys) {
        await RecordStore.instance.setDiary(key, 'synthetic-$key');
      }
      await RecordStore.init();

      expect(
        RecordStore.instance.recentDescending().map((record) => record.key),
        keys.reversed,
      );
      expect(RecordStore.instance.get(keys.first)!.diary,
          'synthetic-${keys.first}');
      expect(RecordStore.instance.stats.recordedDays, 91);
      expect(RecordStore.instance.recentDescending(limit: 100), hasLength(91));
      final sp = await SharedPreferences.getInstance();
      expect(jsonDecode(sp.getString('records_v1')!), hasLength(91));
    },
  );

  for (final write in ['setHit', 'setDiary']) {
    test(
      '$write after profile editing preserves the historical score snapshot',
      () async {
        const engine = FortuneEngine();
        final date = DateTime(2026, 1, 15);
        final key = dayKey(date);
        final edited = Profile(
          name: january31.name,
          birth: DateTime(2001, 6, 15),
          gender: january31.gender,
          birthHour: 9,
        );
        await Prefs.instance.saveProfile(january31);
        final originalTotal =
            engine.generate(Prefs.instance.profile!, date).total;
        await RecordStore.instance.setDiary(
          key,
          'synthetic-original',
          total: originalTotal,
        );
        await Prefs.instance.saveProfile(edited);
        final recomputed = engine.generate(Prefs.instance.profile!, date).total;
        expect(recomputed, isNot(originalTotal),
            reason: 'The fixture must expose a changed score.');
        expect(RecordStore.instance.get(key)!.total, originalTotal);

        // Reproduce RecordScreen's save arguments without mounting ads or
        // bootstrapping the app: it regenerates total from the current profile.
        if (write == 'setHit') {
          await RecordStore.instance.setHit(key, Hit.yes, total: recomputed);
        } else {
          await RecordStore.instance.setDiary(
            key,
            'synthetic-edited',
            total: recomputed,
          );
        }
        await RecordStore.init();
        final restored = RecordStore.instance.get(key)!;
        expect(restored.total, originalTotal);
        expect(restored.total, isNot(recomputed));
        expect(restored.diary,
            write == 'setHit' ? 'synthetic-original' : 'synthetic-edited');
        expect(restored.hit, write == 'setHit' ? Hit.yes : isNull);
        expect(
            RecordStore.instance.stats.averageTotal, originalTotal.toDouble());
        final sp = await SharedPreferences.getInstance();
        expect(
            jsonDecode(sp.getString('records_v1')!)[key]['t'], originalTotal);
      },
    );
  }
}
