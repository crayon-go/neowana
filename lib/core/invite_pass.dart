import 'package:flutter/foundation.dart';

import '../data/remote/connection_repo.dart';
import 'day_key.dart';
import 'lang.dart';
import 'prefs.dart';
import 'today.dart';

/// 새로 받은 초대 이용권 소식.
class PassNews {
  const PassNews({
    required this.name,
    required this.others,
    required this.lastDay,
  });

  /// 새로 연결된 사람 중 첫 사람의 이름.
  final String name;

  /// 같이 들어온 나머지 사람 수.
  final int others;
  final DateTime lastDay;

  String get message {
    final args = {
      'name': name,
      'others': others,
      'date': passUntilLabel(lastDay),
    };
    if (name.trim().isEmpty) {
      return others > 0
          ? tr('새 인연 외 {others}명과 연결돼서 {date}까지 광고 없이 해설을 볼 수 있어요',
              args)
          : tr('새 인연과 연결돼서 {date}까지 광고 없이 해설을 볼 수 있어요', args);
    }
    return others > 0
        ? tr('{name}님 외 {others}명과 연결돼서 {date}까지 광고 없이 해설을 볼 수 있어요',
            args)
        : tr('{name}님과 연결돼서 {date}까지 광고 없이 해설을 볼 수 있어요', args);
  }
}

/// 예: '10월 2일'
String passUntilLabel(DateTime lastDay) =>
    tr('{m}월 {d}일', {'m': lastDay.month, 'd': lastDay.day});

/// 초대 이용권. 규칙과 저장은 [Prefs]에 있고, 여기서는 연결 목록을 볼 때마다
/// 새 연결을 기록하고 새로 받은 이용권을 한 번 알린다.
///
/// 서버나 규칙을 바꾸지 않는다. 연결 문서의 createdAt은 서버가 찍고, 양쪽
/// links 미러에 같은 값이 실리므로 초대한 사람과 받은 사람이 같은 이용권을 받는다.
class InvitePass extends ChangeNotifier {
  InvitePass._();
  static final instance = InvitePass._();

  /// 앱 셸이 스낵바로 한 번 띄우고 비운다.
  final news = ValueNotifier<PassNews?>(null);

  /// 광고 잠금 화면의 '친구 초대'. 앱 셸이 인연 탭으로 옮기고 인연 화면이 초대 화면을 연다.
  final inviteRequests = ValueNotifier<int>(0);

  final _announced = <String>{};

  /// 이번 실행에서 이용권 소식을 띄운 이름인지. 연결 직후 토스트가 겹치지 않게 한다.
  bool announcedFor(String name) => _announced.contains(name);

  void requestInvite() => inviteRequests.value++;

  /// [uid] 계정의 연결 목록을 본다. 오래된 연결은 조용히 기록만 하고,
  /// 이용권이 오늘을 덮는 새 연결만 알린다.
  Future<void> observe(String uid, Iterable<LinkPerson> links) async {
    if (Prefs.instance.activeUid != uid) return;
    final people = {
      for (final p in links)
        if (p.createdAt != null) p.uid: p,
    };
    if (people.isEmpty) return;
    bool isFresh(LinkPerson p) =>
        Today.instance.date.difference(dayStart(p.createdAt!.toDate())).inDays <
        Prefs.passDaysPerLink;
    // 기록이 끝나기 전에 표시해 둔다. 연결 직후 인연 화면이 같은 사람의
    // 연결 토스트를 건너뛸 수 있게.
    final seen = Prefs.instance.passGrants;
    _announced.addAll([
      for (final p in people.values)
        if (!seen.containsKey(p.uid) && isFresh(p)) p.name,
    ]);
    final added = await Prefs.instance.addPassGrants(uid, {
      for (final p in people.values) p.uid: p.createdAt!.toDate(),
    });
    if (added.isEmpty || Prefs.instance.activeUid != uid) return;
    notifyListeners();

    final lastDay = Prefs.instance.passLastDay;
    final fresh = [
      for (final id in added)
        if (isFresh(people[id]!)) people[id]!,
    ];
    if (fresh.isEmpty ||
        lastDay == null ||
        !Prefs.instance.passCovers(Today.instance.date)) {
      return;
    }
    news.value = PassNews(
      name: fresh.first.name,
      others: fresh.length - 1,
      lastDay: lastDay,
    );
  }

  @visibleForTesting
  void reset() {
    news.value = null;
    inviteRequests.value = 0;
    _announced.clear();
  }
}
