import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/analytics.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:neowana/core/prefs.dart';

import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    RecordPreferencesFake({}).install();
    await Prefs.init();
  });

  test('collection is on by default and the setting persists', () async {
    expect(Prefs.instance.analyticsEnabled, isTrue);
    await Analytics.setEnabled(false);
    expect(Prefs.instance.analyticsEnabled, isFalse);
    await Prefs.init();
    expect(Prefs.instance.analyticsEnabled, isFalse);
  });

  test('events carry only fixed labels', () {
    final events = <List<Object>>[];
    final previous = Analytics.sink;
    addTearDown(() => Analytics.sink = previous);
    Analytics.sink = (name, params) => events.add([name, params]);
    Analytics.screen('inyeon');
    Analytics.share('compat');
    Analytics.login('google');
    expect(events, [
      ['screen_view', {'screen_name': 'inyeon', 'screen_class': 'inyeon'}],
      ['share', {'content_type': 'compat'}],
      ['login', {'method': 'google'}],
    ]);
  });

  test('without Firebase nothing is sent and nothing throws', () async {
    final previous = Analytics.sink;
    addTearDown(() => Analytics.sink = previous);
    Analytics.sink = null;
    expect(FirebaseBoot.ready, isFalse);
    Analytics.log('compat_view');
    await Analytics.init();
  });
}
