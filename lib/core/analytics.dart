import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

import 'firebase_boot.dart';
import 'prefs.dart';

/// 이용 통계. 이름·생년월일·초대코드·기록 내용은 매개변수로 넘기지 않는다
/// (개인정보처리방침 7조). 계정 uid도 setUserId로 연결하지 않는다.
class Analytics {
  Analytics._();

  @visibleForTesting
  static void Function(String name, Map<String, Object> params)? sink;

  static bool get _live => sink == null && FirebaseBoot.ready;

  /// 개발 빌드는 운영 통계를 오염시키지 않도록 끈다.
  static Future<void> init() => apply(Prefs.instance.analyticsEnabled);

  static Future<void> apply(bool enabled) async {
    if (!_live) return;
    try {
      await FirebaseAnalytics.instance
          .setAnalyticsCollectionEnabled(enabled && kReleaseMode);
    } catch (e) {
      debugPrint('[이용 통계] 설정 실패: $e');
    }
  }

  static Future<void> setEnabled(bool enabled) async {
    await Prefs.instance.setAnalyticsEnabled(enabled);
    await apply(enabled);
  }

  static void log(String name, [Map<String, Object> params = const {}]) {
    final test = sink;
    if (test != null) return test(name, params);
    if (!_live) return;
    FirebaseAnalytics.instance
        .logEvent(name: name, parameters: params.isEmpty ? null : params)
        .catchError((Object e) => debugPrint('[이용 통계] $name 실패: $e'));
  }

  static void screen(String name) => log('screen_view', {
        'screen_name': name,
        'screen_class': name,
      });

  static void share(String type) => log('share', {'content_type': type});

  static void login(String method) => log('login', {'method': method});
}
