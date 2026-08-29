import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/profile.dart';
import 'day_key.dart';

/// 로컬 저장소 래퍼. 이 앱의 유일한 영속 계층이다.
class Prefs {
  Prefs._(this._sp);
  final SharedPreferences _sp;

  static Prefs? _instance;
  static Prefs get instance => _instance!;

  static Future<void> init() async {
    _instance = Prefs._(await SharedPreferences.getInstance());
    await _instance!._migrateUnlocks();
  }

  static const _kProfile = 'profile';
  static const _kUnlockPrefix = 'unlock_';
  static const _kLegacyUnlockedDates = 'unlocked_dates';
  static const _kNotifyHour = 'notify_hour';
  static const _kNotifyEnabled = 'notify_enabled';
  static const _kTarotDrawDate = 'tarot_draw_date';
  static const _kStreak = 'streak';
  static const _kLastOpen = 'last_open';
  static const _kPartners = 'compat_partners';
  static const _kPartnersImported = 'partners_imported';

  // ── 프로필 ─────────────────────────────────────────────────

  Profile? get profile {
    final raw = _sp.getString(_kProfile);
    if (raw == null) return null;
    try {
      return Profile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null; // 스키마가 바뀐 구버전 데이터는 버린다
    }
  }

  Future<void> saveProfile(Profile p) =>
      _sp.setString(_kProfile, jsonEncode(p.toJson()));

  // ── 리워드 광고 잠금 해제 ───────────────────────────────────
  //
  // 광고를 본 날짜를 기능별로 기록해 같은 날 재방문 시 다시 광고를 요구하지
  // 않는다. 하루에 두 번 광고를 강요하면 반드시 이탈한다.
  //
  // 기능별로 나눈 이유: 예전에는 키 하나를 상세운세와 타로가 공유해서
  // 한쪽에서 영상을 한 번 보면 다른 쪽도 같이 열렸다. 궁합까지 같은 키를
  // 쓰면 리워드 수익이 기능 수만큼 희석된다.

  static const featureDetail = 'detail';
  static const featureTarot = 'tarot';
  static const featureCompat = 'compat';
  static const featureRelation = 'relation';

  bool isUnlocked(String feature, DateTime date) =>
      (_sp.getStringList(_kUnlockPrefix + feature) ?? const [])
          .contains(dayKey(date));

  Future<void> unlock(String feature, DateTime date) async {
    final storageKey = _kUnlockPrefix + feature;
    final list = _sp.getStringList(storageKey) ?? <String>[];
    final key = dayKey(date);
    if (list.contains(key)) return;
    list.add(key);
    // 최근 14일만 유지 — 무한히 쌓일 필요가 없다
    if (list.length > 14) list.removeRange(0, list.length - 14);
    await _sp.setStringList(storageKey, list);
  }

  /// 기능별로 나뉘기 전에 저장된 값을 상세운세 쪽으로 한 번 옮긴다.
  Future<void> _migrateUnlocks() async {
    final legacy = _sp.getStringList(_kLegacyUnlockedDates);
    if (legacy == null) return;
    if (_sp.getStringList(_kUnlockPrefix + featureDetail) == null) {
      await _sp.setStringList(_kUnlockPrefix + featureDetail, legacy);
    }
    await _sp.remove(_kLegacyUnlockedDates);
  }

  // ── 궁합 상대 목록 ─────────────────────────────────────────
  //
  // 궁합을 다시 볼 때마다 생년월일을 또 입력하게 만들면 두 번째 조회가
  // 일어나지 않는다. 최근 상대를 눌러서 바로 볼 수 있어야 한다.
  //
  // 상한 5명: 목록이 길어지면 남의 생년월일을 잔뜩 들고 있는 앱이 된다.
  // 데이터 세이프티 신고 항목은 늘지 않지만(전부 기기 내부), 적을수록 좋다.

  static const partnerLimit = 5;

  List<Profile> get partners {
    final raw = _sp.getStringList(_kPartners) ?? const <String>[];
    final out = <Profile>[];
    for (final s in raw) {
      try {
        out.add(Profile.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {
        // 한 항목이 깨져도 나머지는 살린다
      }
    }
    return out;
  }

  /// 최근 본 상대를 목록 맨 앞에 올린다. 이름과 생일이 같으면 같은 사람으로
  /// 보고 갱신한다(시간만 나중에 채워 넣는 경우가 흔하다).
  Future<void> rememberPartner(Profile p) async {
    final key = '${p.name}|${dayKey(p.birth)}';
    final kept = partners.where((o) => '${o.name}|${dayKey(o.birth)}' != key);
    final next = [p, ...kept].take(partnerLimit).toList();
    await _sp.setStringList(
      _kPartners,
      next.map((o) => jsonEncode(o.toJson())).toList(),
    );
  }

  Future<void> forgetPartner(Profile p) async {
    final key = '${p.name}|${dayKey(p.birth)}';
    final next = partners
        .where((o) => '${o.name}|${dayKey(o.birth)}' != key)
        .map((o) => jsonEncode(o.toJson()))
        .toList();
    await _sp.setStringList(_kPartners, next);
  }

  /// 첫 로그인 때 궁합 상대 목록을 인연 지도 연락처로 가져갈지 한 번만 묻는다.
  bool get partnersImported => _sp.getBool(_kPartnersImported) ?? false;
  Future<void> markPartnersImported() => _sp.setBool(_kPartnersImported, true);

  // ── 타로 1일 1회 ───────────────────────────────────────────

  bool canDrawTarot(DateTime date) =>
      _sp.getString(_kTarotDrawDate) != dayKey(date);

  Future<void> markTarotDrawn(DateTime date) =>
      _sp.setString(_kTarotDrawDate, dayKey(date));

  // ── 알림 설정 ──────────────────────────────────────────────

  bool get notifyEnabled => _sp.getBool(_kNotifyEnabled) ?? true;
  Future<void> setNotifyEnabled(bool v) => _sp.setBool(_kNotifyEnabled, v);

  int get notifyHour => _sp.getInt(_kNotifyHour) ?? 8;
  Future<void> setNotifyHour(int h) => _sp.setInt(_kNotifyHour, h);

  // ── 연속 출석 ──────────────────────────────────────────────
  //
  // 연속 방문일 표시는 붙이는 비용이 거의 없는데 리텐션 효과가 크다.
  // "3일 연속"을 본 사용자는 4일째에 돌아올 이유가 하나 더 생긴다.

  int get streak => _sp.getInt(_kStreak) ?? 0;

  /// 마지막 방문일 키. [touchStreak]가 오늘로 덮어쓰기 **전에** 읽어야
  /// "어제 앱을 열었는가"를 판단할 수 있다.
  String? get lastOpenKey => _sp.getString(_kLastOpen);

  /// 앱 진입 시 한 번 호출. 갱신된 연속일수를 돌려준다.
  Future<int> touchStreak(DateTime today) async {
    final last = _sp.getString(_kLastOpen);
    final todayKey = dayKey(today);
    if (last == todayKey) return streak;

    final yesterdayKey = dayKey(today.subtract(const Duration(days: 1)));
    final next = (last == yesterdayKey) ? streak + 1 : 1;

    await _sp.setInt(_kStreak, next);
    await _sp.setString(_kLastOpen, todayKey);
    return next;
  }
}
