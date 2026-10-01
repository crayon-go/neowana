import 'package:flutter/foundation.dart';

/// 주간 리포트 알림을 눌러 들어왔다. 앱 셸이 인연 탭으로 옮기고, 인연 화면이
/// 목록을 받은 뒤 리포트를 연다. 로그인 복원이 늦어도 그때까지 기다린다.
class WeeklyLanding {
  WeeklyLanding._();
  static final instance = WeeklyLanding._();

  final pending = ValueNotifier<bool>(false);

  void request() => pending.value = true;

  /// 한 번만 연다.
  bool take() {
    if (!pending.value) return false;
    pending.value = false;
    return true;
  }
}
