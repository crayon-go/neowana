import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/profile.dart';
import 'day_key.dart';
import 'lang.dart';

/// 로컬 설정과 계정별 프로필 캐시. ProfileSession이 확인한 계정을 선택한다.
class Prefs {
  Prefs._(this._sp)
      : _values = {
          for (final key in _sp.getKeys()) key: _sp.get(key)!,
        };
  final SharedPreferences _sp;
  // SharedPreferences updates its cache before disk accepts a write. Only read
  // these committed snapshots, including after switching away and back.
  final Map<String, Object> _values;
  Future<void> _pending = Future<void>.value();
  String? _activeUid;
  final _profileChanges = ValueNotifier<int>(0);

  String? get activeUid => _activeUid;
  ValueListenable<int> get profileChanges => _profileChanges;

  static String storageKey(String base, String? uid) =>
      uid == null ? base : '$base::${Uri.encodeComponent(uid)}';

  /// Omitted/null uid selects the active scope. Use storageKey(base, null)
  /// to explicitly address guest data while an account is active.
  String scopedKey(String base, {String? uid}) =>
      storageKey(base, uid ?? _activeUid);

  /// Memory-only selector. ProfileSession owns verified account identity.
  Future<void> activateAccount(String? uid) async {
    if (_activeUid == uid) return;
    _activeUid = uid;
    _profileChanges.value++;
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> _write(String key, Object value) async {
    final bool saved;
    if (value is String) {
      saved = await _sp.setString(key, value);
    } else if (value is bool) {
      saved = await _sp.setBool(key, value);
    } else if (value is int) {
      saved = await _sp.setInt(key, value);
    } else if (value is List<String>) {
      saved = await _sp.setStringList(key, value);
    } else {
      throw StateError('Unsupported preference type');
    }
    if (!saved) throw StateError(tr('설정을 저장하지 못했어요. 다시 시도해 주세요.'));
    _values[key] = value;
  }

  Future<void> _remove(String key) async {
    if (!await _sp.remove(key)) {
      throw StateError(tr('설정을 저장하지 못했어요. 다시 시도해 주세요.'));
    }
    _values.remove(key);
  }

  static Prefs? _instance;
  static Prefs get instance => _instance!;

  static Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    await sp.reload();
    _instance = Prefs._(sp);
    await _instance!._migrateUnlocks();
  }

  static const _kProfile = 'profile';
  static const _kProfileRecovery = 'profile_recovery_v1';
  static const _kProfileConflicts = 'profile_conflicts_v1';
  static const _kUnlockPrefix = 'unlock_';
  static const _kLegacyUnlockedDates = 'unlocked_dates';
  static const _kNotifyHour = 'notify_hour';
  static const _kNotifyMinutesSinceMidnight = 'notify_minutes_since_midnight';
  static const _kNotifyEnabled = 'notify_enabled';
  static const _kTarotDrawDate = 'tarot_draw_date';
  static const _kStreak = 'streak';
  static const _kLastOpen = 'last_open';
  static const _kStreakCelebrated = 'streak_celebrated';
  static const _kPartners = 'compat_partners';
  static const _kPartnersImported = 'partners_imported';
  static const _kInstallInvite = 'install_invite';
  static const _kInstallInviteLanded = 'install_invite_landed';
  static const _kInstallChallenge = 'install_challenge';
  static const _kInstallChallengeLanded = 'install_challenge_landed';
  static const _kAnalyticsEnabled = 'analytics_enabled';
  static const _kAppLang = 'app_lang';
  static const _kPassGrants = 'invite_pass_grants';

  // ── 프로필 ─────────────────────────────────────────────────

  Object? get _profileRaw => _values[scopedKey(_kProfile)];

  static ({Profile? profile, int? revision, bool needsSync})? _parseProfile(
      Object? raw) {
    if (raw is! String) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      if (!json.containsKey('profile')) {
        return (
          profile: Profile.fromJson(json),
          revision: null,
          needsSync: true,
        );
      }
      if (json['profile'] is! Map<String, dynamic> ||
          json['needsSync'] is! bool ||
          (json['revision'] != null && json['revision'] is! int)) {
        return null;
      }
      Profile? profile;
      try {
        profile = Profile.fromJson(json['profile'] as Map<String, dynamic>);
      } catch (_) {
        // Malformed server data still has committed revision/sync metadata.
      }
      return (
        profile: profile,
        revision: json['revision'] as int?,
        needsSync: json['needsSync'] as bool,
      );
    } catch (_) {
      return null;
    }
  }

  static String? _validationError(Profile p) {
    try {
      return p.validationError;
    } catch (_) {
      return tr('프로필 정보를 확인하고 다시 입력해 주세요.');
    }
  }

  /// Calendar-invalid drafts remain readable so that the user can repair them.
  Profile? get profile => _parseProfile(_profileRaw)?.profile;
  bool get hasProfileData => _profileRaw != null;
  bool get profileNeedsSync => _parseProfile(_profileRaw)?.needsSync ?? false;
  int? get profileRevision => _parseProfile(_profileRaw)?.revision;
  String? get profileError {
    if (!hasProfileData) return null;
    final p = profile;
    return p == null
        ? tr('저장된 프로필을 읽지 못했어요. 정보를 다시 입력해 주세요.')
        : _validationError(p);
  }

  Future<void> saveProfile(Profile p,
      {bool needsSync = true, int? revision}) async {
    final error = _validationError(p);
    if (error != null) throw FormatException(error);
    return _commitProfileData(p.toJson(),
        needsSync: needsSync, revision: revision, server: false);
  }

  Future<void> restoreProfile(Profile p, {required int revision}) =>
      cacheServerProfile(p, revision: revision);

  Future<void> cacheServerProfile(Profile p, {int? revision}) =>
      cacheServerProfileData(p.toJson(), revision: revision);

  /// Preserve JSON fields verbatim, even when Profile.fromJson rejects them.
  Future<void> cacheServerProfileData(Map<String, dynamic> data,
          {int? revision}) =>
      _commitProfileData(data,
          needsSync: false, revision: revision, server: true);

  /// Back up a remote version before keeping/editing the local version.
  /// Does not replace the active profile or notify profile listeners.
  Future<void> preserveProfileSource(Map<String, dynamic> data,
      {int? revision}) async {
    final uid = _activeUid;
    final raw = _profileEnvelope(data, needsSync: false, revision: revision);
    return _enqueue(() => _backupProfile(raw, uid));
  }

  static String _profileEnvelope(Map<String, dynamic> data,
      {required bool needsSync, required int? revision}) {
    try {
      return jsonEncode({
        'profile': data,
        'revision': revision,
        'needsSync': needsSync,
      }, toEncodable: (_) {
        throw const FormatException('Unsupported JSON value');
      });
    } catch (_) {
      throw FormatException(tr('프로필 원본에 저장할 수 없는 형식이 있어요.'));
    }
  }

  Future<void> _backupProfile(Object raw, String? uid) async {
    if (raw is! String) {
      throw StateError(tr('저장된 프로필의 형식을 보존할 수 없어요.'));
    }
    final recoveryKey = storageKey(_kProfileRecovery, uid);
    final conflictsKey = storageKey(_kProfileConflicts, uid);
    final recovery = _values[recoveryKey];
    final conflicts = _values[conflictsKey];
    if ((recovery != null && recovery is! String) ||
        (conflicts != null && conflicts is! List<String>)) {
      throw StateError(tr('프로필 원본보관공간을 확인해 주세요. 저장 형식이 올바르지 않아요.'));
    }
    final entries = conflicts as List<String>? ?? const <String>[];
    if (recovery == raw || entries.contains(raw)) return;
    if (recovery == null) {
      await _write(recoveryKey, raw);
    } else {
      if (entries.length >= 10) {
        throw StateError(tr('프로필 원본보관공간을 확인해 주세요. 기존 원본은 자동 삭제하지 않아요.'));
      }
      await _write(conflictsKey, [...entries, raw]);
    }
  }

  Future<void> _commitProfileData(Map<String, dynamic> data,
      {required bool needsSync,
      required int? revision,
      required bool server}) async {
    final uid = _activeUid;
    final key = storageKey(_kProfile, uid);
    final next =
        _profileEnvelope(data, needsSync: needsSync, revision: revision);
    final nextProfile = _parseProfile(next)?.profile;
    return _enqueue(() async {
      final raw = _values[key];
      final old = _parseProfile(raw);
      final oldProfile = old?.profile;
      final sameProfile = oldProfile != null &&
          nextProfile != null &&
          mapEquals(oldProfile.toJson(), nextProfile.toJson());
      if (raw != null &&
          (oldProfile == null ||
              _validationError(oldProfile) != null ||
              (server &&
                  !sameProfile &&
                  (old!.needsSync ||
                      nextProfile == null ||
                      _validationError(nextProfile) != null)))) {
        await _backupProfile(raw, uid);
      }
      await _write(key, next);
      if (_activeUid == uid) _profileChanges.value++;
    });
  }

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

  /// 광고로 연 날이거나, 초대 이용권이 [date]를 덮으면 열려 있다.
  bool isUnlocked(String feature, DateTime date) =>
      (_values[scopedKey(_kUnlockPrefix + feature)] as List<String>? ??
              const [])
          .contains(dayKey(date)) ||
      passCovers(date);

  // ── 초대 이용권 ────────────────────────────────────────────
  //
  // 인연이 한 명 연결될 때마다 양쪽 모두 [passDaysPerLink]일 동안 광고 없이
  // 해설을 연다. 연결 시각은 서버가 찍은 createdAt이라 기기마다 같게 나온다.
  // 상대 uid별로 처음 본 시각만 남긴다 — 끊었다 다시 이어도 새로 주지 않는다.

  static const passDaysPerLink = 3;

  /// 연결 시각들로 이용권 기간(첫날, 마지막 날)을 낸다. 연결한 날부터 3일이고,
  /// 이용권이 남아 있는 동안 또 연결되면 끝난 다음 날부터 이어 붙인다.
  static List<(DateTime, DateTime)> passWindowsOf(Iterable<DateTime> grants) {
    final windows = <(DateTime, DateTime)>[];
    for (final g in [...grants]..sort()) {
      final day = dayStart(g);
      final prev = windows.isEmpty ? null : windows.last;
      if (prev != null && !day.isAfter(prev.$2)) {
        final end = prev.$2;
        windows.last = (prev.$1, DateTime(end.year, end.month, end.day + passDaysPerLink));
      } else {
        windows.add((day, DateTime(day.year, day.month, day.day + passDaysPerLink - 1)));
      }
    }
    return windows;
  }

  static DateTime? passLastDayOf(Iterable<DateTime> grants) {
    final windows = passWindowsOf(grants);
    return windows.isEmpty ? null : windows.last.$2;
  }

  Map<String, int> get passGrants => _grantsAt(scopedKey(_kPassGrants));

  Map<String, int> _grantsAt(String key) {
    final raw = _values[key];
    if (raw is! String) return const {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          if (e.key is String && e.value is int) e.key as String: e.value as int,
      };
    } catch (_) {
      return const {};
    }
  }

  List<DateTime> get _passGrantTimes => [
        for (final ms in passGrants.values)
          DateTime.fromMillisecondsSinceEpoch(ms),
      ];

  DateTime? get passLastDay => passLastDayOf(_passGrantTimes);

  bool passCovers(DateTime date) {
    final day = dayStart(date);
    return passWindowsOf(_passGrantTimes)
        .any((w) => !day.isBefore(w.$1) && !day.isAfter(w.$2));
  }

  /// 처음 보는 상대만 더한다. 새로 더한 uid를 돌려준다.
  Future<Set<String>> addPassGrants(String uid, Map<String, DateTime> seen) {
    final key = scopedKey(_kPassGrants, uid: uid);
    return _enqueue(() async {
      final current = _grantsAt(key);
      final added = {
        for (final e in seen.entries)
          if (!current.containsKey(e.key)) e.key,
      };
      if (added.isEmpty) return added;
      await _write(
        key,
        jsonEncode({
          ...current,
          for (final id in added) id: seen[id]!.millisecondsSinceEpoch,
        }),
      );
      return added;
    });
  }

  Future<void> unlock(String feature, DateTime date) {
    final key = scopedKey(_kUnlockPrefix + feature);
    return _enqueue(() async {
      final list = List<String>.of(_values[key] as List<String>? ?? []);
      final dateKey = dayKey(date);
      if (list.contains(dateKey)) return;
      list.add(dateKey);
      // 최근 14일만 유지 — 무한히 쌓일 필요가 없다
      if (list.length > 14) list.removeRange(0, list.length - 14);
      await _write(key, list);
    });
  }

  /// 기능별로 나뉘기 전에 저장된 값을 상세운세 쪽으로 한 번 옮긴다.
  Future<void> _migrateUnlocks() async {
    final legacy = _values[_kLegacyUnlockedDates];
    if (legacy is! List<String>) return;
    if (!_values.containsKey(_kUnlockPrefix + featureDetail)) {
      await _write(_kUnlockPrefix + featureDetail, legacy);
    }
    if (!await _sp.remove(_kLegacyUnlockedDates)) {
      throw StateError(tr('잠금 해제 기록을 옮기지 못했어요.'));
    }
    _values.remove(_kLegacyUnlockedDates);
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
    final raw = _partnerEntries(scopedKey(_kPartners));
    final out = <Profile>[];
    for (final s in raw) {
      final p = _parsePartner(s);
      if (p != null) out.add(p);
    }
    return out;
  }

  List<String> _partnerEntries(String key) {
    final raw = _values[key];
    if (raw == null) return const [];
    if (raw is! List<String>) {
      throw StateError(tr('저장된 상대 목록의 형식을 확인해 주세요.'));
    }
    return raw;
  }

  static Profile? _parsePartner(String raw) {
    try {
      final p = Profile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return _validationError(p) == null ? p : null;
    } catch (_) {
      return null;
    }
  }

  static bool _samePartner(Profile a, Profile b) =>
      a.name == b.name &&
      a.birth.dateKey == b.birth.dateKey &&
      a.lunar == b.lunar &&
      a.leapMonth == b.leapMonth;

  /// 최근 본 상대를 목록 맨 앞에 올린다. 이름, 달력과 생일이 같으면 같은 사람으로
  /// 보고 갱신한다(시간만 나중에 채워 넣는 경우가 흔하다).
  Future<void> rememberPartner(Profile p) async {
    final key = scopedKey(_kPartners);
    final error = _validationError(p);
    if (error != null) throw FormatException(error);
    return _enqueue(() async {
      final next = [jsonEncode(p.toJson())];
      var validCount = 1;
      for (final raw in _partnerEntries(key)) {
        final old = _parsePartner(raw);
        if (old == null) {
          next.add(
              raw); // Unreadable entries are not part of the five-item cap.
        } else if (!_samePartner(old, p) && validCount < partnerLimit) {
          next.add(raw);
          validCount++;
        }
      }
      await _write(key, next);
    });
  }

  Future<void> forgetPartner(Profile p) {
    final key = scopedKey(_kPartners);
    return _enqueue(() async {
      final next = _partnerEntries(key).where((raw) {
        final old = _parsePartner(raw);
        return old == null || !_samePartner(old, p);
      }).toList();
      await _write(key, next);
    });
  }

  /// 첫 로그인 때 궁합 상대 목록을 인연 지도 연락처로 가져갈지 한 번만 묻는다.
  bool get partnersImported =>
      _values[scopedKey(_kPartnersImported)] as bool? ?? false;
  Future<void> markPartnersImported() {
    final key = scopedKey(_kPartnersImported);
    return _enqueue(() => _write(key, true));
  }

  // ── 타로 1일 1회 ───────────────────────────────────────────

  bool canDrawTarot(DateTime date) =>
      _values[scopedKey(_kTarotDrawDate)] != dayKey(date);

  Future<void> markTarotDrawn(DateTime date) {
    final key = scopedKey(_kTarotDrawDate);
    return _enqueue(() => _write(key, dayKey(date)));
  }

  // ── 알림 설정 ──────────────────────────────────────────────

  bool get notifyEnabled => _values[_kNotifyEnabled] as bool? ?? true;
  Future<void> setNotifyEnabled(bool v) =>
      _enqueue(() => _write(_kNotifyEnabled, v));

  int get _notifyMinutesSinceMidnight {
    final minutes = _values[_kNotifyMinutesSinceMidnight];
    if (minutes is int && minutes >= 0 && minutes < 24 * 60) return minutes;
    final hour = _values[_kNotifyHour];
    return (hour is int && hour >= 0 && hour < 24 ? hour : 8) * 60;
  }

  int get notifyHour => _notifyMinutesSinceMidnight ~/ 60;
  int get notifyMinute => _notifyMinutesSinceMidnight % 60;

  Future<void> setNotifyTime(int hour, int minute) async {
    RangeError.checkValueInInterval(hour, 0, 23, 'hour');
    RangeError.checkValueInInterval(minute, 0, 59, 'minute');
    return _enqueue(
        () => _write(_kNotifyMinutesSinceMidnight, hour * 60 + minute));
  }

  Future<void> setNotifyHour(int h) => setNotifyTime(h, notifyMinute);

  // ── 설치 초대 ──────────────────────────────────────────────
  // 설치 단위 값이라 계정별로 나누지 않는다. null은 확인 전, ''는 없음·사용함.

  String? get installInvite => _values[_kInstallInvite] as String?;
  Future<void> setInstallInvite(String code) =>
      _enqueue(() => _write(_kInstallInvite, code));

  bool get installInviteLanded =>
      _values[_kInstallInviteLanded] as bool? ?? false;
  Future<void> markInstallInviteLanded() =>
      _enqueue(() => _write(_kInstallInviteLanded, true));

  /// 받은 궁합 도전장(JSON). 보낸 사람의 사주 요약만 들어 있다.
  String? get installChallenge => _values[_kInstallChallenge] as String?;
  Future<void> setInstallChallenge(String json) =>
      _enqueue(() => _write(_kInstallChallenge, json));

  bool get installChallengeLanded =>
      _values[_kInstallChallengeLanded] as bool? ?? false;
  Future<void> markInstallChallengeLanded() =>
      _enqueue(() => _write(_kInstallChallengeLanded, true));

  // ── 이용 통계 ──────────────────────────────────────────────

  bool get analyticsEnabled => _values[_kAnalyticsEnabled] as bool? ?? true;
  Future<void> setAnalyticsEnabled(bool on) =>
      _enqueue(() => _write(_kAnalyticsEnabled, on));

  /// 설정에서 고른 언어 코드('ko'·'ja'). 없으면 기기 언어를 따른다(`L.resolve`).
  /// 계정이 아니라 기기 설정이라 계정별 열쇠를 쓰지 않는다.
  String? get appLang => _values[_kAppLang] as String?;
  Future<void> setAppLang(String? code) => _enqueue(
      () => code == null ? _remove(_kAppLang) : _write(_kAppLang, code));

  // ── 연속 출석 ──────────────────────────────────────────────
  //
  // 연속 방문일 표시는 붙이는 비용이 거의 없는데 리텐션 효과가 크다.
  // "3일 연속"을 본 사용자는 4일째에 돌아올 이유가 하나 더 생긴다.

  int get streak => _values[scopedKey(_kStreak)] as int? ?? 0;

  /// 마지막 방문일 키. [touchStreak]가 오늘로 덮어쓰기 **전에** 읽어야
  /// "어제 앱을 열었는가"를 판단할 수 있다.
  String? get lastOpenKey => _values[scopedKey(_kLastOpen)] as String?;

  /// 연속 방문 기념을 띄운 날과 기념일수. 예: '20261001:7'. 같은 날 다시
  /// 앱을 열어도 한 번만 띄우고, 끊겼다가 다시 같은 기념일에 닿으면 또 띄운다.
  String? get streakCelebrated =>
      _values[scopedKey(_kStreakCelebrated)] as String?;

  bool wasStreakCelebrated(DateTime today, int days) =>
      streakCelebrated == '${dayKey(today)}:$days';

  Future<void> markStreakCelebrated(DateTime today, int days) {
    final key = scopedKey(_kStreakCelebrated);
    return _enqueue(() => _write(key, '${dayKey(today)}:$days'));
  }

  /// 앱 진입 시 한 번 호출. 갱신된 연속일수를 돌려준다.
  Future<int> touchStreak(DateTime today) {
    final lastKey = scopedKey(_kLastOpen);
    final streakKey = scopedKey(_kStreak);
    return _enqueue(() async {
      final last = _values[lastKey];
      final todayKey = dayKey(today);
      final count = _values[streakKey] as int? ?? 0;
      if (last == todayKey) return count;

      final yesterdayKey = dayKey(today.subtract(const Duration(days: 1)));
      final next = (last == yesterdayKey) ? count + 1 : 1;

      await _write(streakKey, next);
      await _write(lastKey, todayKey);
      return next;
    });
  }
}
