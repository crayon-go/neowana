import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import 'day_key.dart';

/// 앱 전체가 공유하는 "오늘".
///
/// 이전에는 화면마다 `DateTime.now()`를 따로 불렀다. 그래서 앱을 켜둔 채
/// 자정이 지나면 어제 운세·어제 연속일수가 그대로 남았고, 앱을 완전히 죽여야
/// 갱신됐다. 매일 열게 만드는 것이 이 앱의 전부인데 정작 날짜가 안 넘어갔다.
///
/// 이제 날짜는 여기 한 곳에만 있고, 바뀌면 [notifyListeners]로 알린다.
class Today extends ChangeNotifier {
  Today._();

  static final Today instance = Today._();

  DateTime _date = dayStart(clock.now());
  Timer? _timer;

  /// 오늘 00:00
  DateTime get date => _date;

  String get key => dayKey(_date);

  /// 시계 시각이 필요한 곳(인사말 등)에서만 쓴다. 날짜 판단에는 쓰지 말 것.
  DateTime get now => clock.now();

  /// 날짜가 넘어갔는지 확인한다. 넘어갔으면 알리고 true.
  bool refresh() {
    final current = dayStart(clock.now());
    if (current == _date) return false;
    _date = current;
    notifyListeners();
    return true;
  }

  /// 다음 자정에 스스로 깨어나도록 예약한다.
  ///
  /// 앱을 계속 보고 있는 동안에도 날짜가 넘어가야 하므로 필요하다.
  /// 백그라운드에 있다가 돌아오는 경우는 [refresh]가 처리한다.
  void scheduleMidnightTick() {
    _timer?.cancel();
    final now = clock.now();
    // day + 1은 DateTime이 월·연 넘김까지 정규화해준다.
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    // 경계에 정확히 맞추려다 한 틱 모자라 실패하는 것을 피해 몇 초 뒤에 깨운다.
    _timer =
        Timer(nextMidnight.difference(now) + const Duration(seconds: 5), () {
      refresh();
      scheduleMidnightTick();
    });
  }

  void cancelMidnightTick() {
    _timer?.cancel();
    _timer = null;
  }
}
