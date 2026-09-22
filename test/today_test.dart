import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/today.dart';

void main() {
  tearDown(() => Today.instance.cancelMidnightTick());

  test('injected clock refreshes the day without changing the system clock',
      () {
    var now = DateTime(2026, 9, 19, 23, 59);
    withClock(Clock(() => now), () {
      Today.instance.refresh();
      expect(Today.instance.key, '20260919');
      expect(Today.instance.now, now);
      now = DateTime(2026, 9, 20);
      expect(Today.instance.refresh(), isTrue);
      expect(Today.instance.key, '20260920');
      expect(Today.instance.refresh(), isFalse);
    });
  });

  testWidgets('midnight timer uses the injected clock', (tester) async {
    var now = DateTime(2026, 9, 19, 23, 59, 59);
    await withClock(Clock(() => now), () async {
      Today.instance.refresh();
      Today.instance.scheduleMidnightTick();
      now = DateTime(2026, 9, 20, 0, 0, 5);
      await tester.pump(const Duration(seconds: 6));
      expect(Today.instance.key, '20260920');
      Today.instance.cancelMidnightTick();
    });
  });
}
