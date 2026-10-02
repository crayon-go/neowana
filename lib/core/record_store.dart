import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/day_record.dart';
import '../data/record_stats.dart';
import 'day_key.dart';
import 'prefs.dart';

/// 사용자가 남긴 하루 기록(적중 피드백 · 일기)의 저장소.
///
/// 저장소는 SharedPreferences 하나이고, **커지는 리스트가 아니라 단일 JSON
/// 맵 키**(`records_v1`)를 쓴다. 기록 하나가 100바이트 안쪽이라 1년치가
/// 수십 KB다. sqflite를 넣으면 플러그인과 비동기 마이그레이션과 두 번째
/// 진실 원천이 생기는데 얻는 것이 없다.
///
/// 그래도 전부 이 클래스 뒤에 숨겨 두어, 나중에 규모가 달라지면 저장 방식만
/// 갈아끼울 수 있게 한다.
class RecordStore {
  RecordStore._(this._sp, String? accountUid)
      : ownerUid = accountUid,
        _key = Prefs.storageKey(_kRecords, accountUid),
        _recoveryKey = Prefs.storageKey(_kRecovery, accountUid);

  final SharedPreferences _sp;
  final String? ownerUid;
  // Pending writes keep their original scope even after instance is replaced.
  final String _key;
  final String _recoveryKey;

  static RecordStore? _instance;
  static RecordStore get instance => _instance!;
  static RecordStore? get current => _instance;
  static SharedPreferences? _registryPreferences;
  static final _stores = <String, Future<RecordStore>>{};

  static const _kRecords = 'records_v1';
  static const _kRecovery = 'records_recovery_v1';

  /// 일기 길이 상한. 긴 글을 쓰는 앱이 아니고, 저장소가 무한히 커지는 것도 막는다.
  static const diaryMaxLength = 200;

  Map<String, DayRecord> _cache = {};
  Map<String, dynamic> _entries = {};
  Future<void> _writes = Future<void>.value();
  final _changes = ValueNotifier<int>(0);
  Object? _loadedSource;
  String? _raw;
  Object? _recoveryRaw;
  bool _wholeCorruption = false;
  bool _hadCorruption = false;
  bool _recoveryReady = false;

  bool get hadCorruption => _hadCorruption;
  ValueListenable<int> get changes => _changes;

  bool get hasExportData =>
      _entries.isNotEmpty || _hadCorruption || _recoveryRaw != null;

  /// A detached JSON snapshot of confirmed state, never the plugin's eager cache.
  /// Recovery values retain their original types; unsupported JSON fails closed.
  Future<Map<String, dynamic>> exportSnapshot() async {
    Future<void> pending;
    do {
      pending = _writes;
      await pending;
    } while (!identical(pending, _writes));
    final snapshot = <String, dynamic>{
      'schemaVersion': 1,
      'exportedAtUTC': DateTime.now().toUtc().toIso8601String(),
      'scope': ownerUid == null ? 'guest' : 'account',
      'records': _entries,
      'validRecords': {
        for (final record in _cache.values) record.key: record.toJson(),
      },
      if (_hadCorruption || _recoveryRaw != null)
        'recovery': {
          if (_hadCorruption) 'source': _loadedSource,
          if (_recoveryRaw != null) 'recoverySource': _recoveryRaw,
        },
    };
    return jsonDecode(jsonEncode(snapshot, toEncodable: (_) {
      throw const FormatException('Unsupported record export value');
    })) as Map<String, dynamic>;
  }

  /// 백업이 실제 저장된 경우에만 원본 보관 안내를 보여준다.
  bool get recoveryNotice => _hadCorruption && _recoveryReady;

  /// Null selects guest records; account records never inherit or remove them.
  static Future<void> init({String? accountUid}) async {
    final sp = await SharedPreferences.getInstance();
    if (!identical(sp, _registryPreferences)) {
      _registryPreferences = sp;
      _stores.clear();
    }
    // reload() can return native memory changed by a failed commit. Reuse the
    // confirmed snapshot and queue, including while this scope is still loading.
    _instance = await _stores.putIfAbsent(
      Prefs.storageKey(_kRecords, accountUid),
      () async {
        final store = RecordStore._(sp, accountUid);
        await store._load();
        return store;
      },
    );
  }

  Future<void> _load() async {
    final raw = _loadedSource = _sp.get(_key);
    _recoveryRaw = _sp.get(_recoveryKey);
    if (raw == null) return;
    if (raw is! String) {
      _hadCorruption = _wholeCorruption = true;
      return; // 문자열 원본으로 보관할 수 없는 값은 덮어쓰지 않는다.
    }
    _raw = raw;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      _entries = Map.of(decoded);
      decoded.forEach((key, value) {
        try {
          _cache[key] = DayRecord.fromJson(key, value as Map<String, dynamic>);
        } catch (_) {
          _hadCorruption = true;
        }
      });
    } catch (_) {
      _hadCorruption = _wholeCorruption = true;
    }
    try {
      await _ensureRecovery();
    } catch (_) {
      // 읽기는 계속 허용하지만 백업 실패 시 다음 쓰기도 반드시 차단한다.
    }
  }

  Future<void> _ensureRecovery() async {
    if (!_hadCorruption || _recoveryReady) return;
    final raw = _raw;
    if (raw == null) throw StateError('Record source is not a string');
    if (_recoveryRaw == null) {
      if (!await _sp.setString(_recoveryKey, raw)) {
        throw StateError('Record backup failed');
      }
      _recoveryRaw = raw;
    }
    // 최초 백업을 교체하거나 잘라내지 않는다. 이후 손상 항목은 records_v1에
    // 그대로 남긴다. 전체 손상이 새로 발생하면 보관 공간 없이 덮어쓸 수 없다.
    if (_recoveryRaw is! String || (_wholeCorruption && _recoveryRaw != raw)) {
      throw StateError('Record source cannot be safely backed up');
    }
    _recoveryReady = true;
  }

  Future<void> _update(
    String key,
    DayRecord Function(DayRecord?) change,
  ) {
    final write = _writes.then((_) async {
      if (DayRecord(key: key).date == null) {
        throw ArgumentError.value(key, 'key', 'Invalid record date');
      }
      await _ensureRecovery();
      if (_entries.containsKey(key) && !_cache.containsKey(key)) {
        throw StateError('Cannot overwrite an unreadable record');
      }
      final updated = change(_cache[key]);
      final cache = Map<String, DayRecord>.of(_cache);
      final entries = Map<String, dynamic>.of(_entries);
      final json = Map<String, dynamic>.of(entries[key] ?? {});
      json.remove('h');
      json.remove('d');
      json.remove('t');
      json.remove('m');
      json.addAll(updated.toJson());
      if (updated.isEmpty && updated.total == null && json.isEmpty) {
        cache.remove(key);
        entries.remove(key);
      } else {
        cache[key] = updated;
        entries[key] = json;
      }
      if (!await _sp.setString(_key, jsonEncode(entries))) {
        throw StateError('Record save failed');
      }
      // 커밋 전에는 읽기 결과도, 다음 쓰기의 기반도 바꾸지 않는다.
      _cache = cache;
      _entries = entries;
      _changes.value++;
    });
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return write;
  }

  // ── 읽기 ───────────────────────────────────────────────────

  DayRecord? get(String key) => _cache[key];

  /// 최근 기록부터. 날짜 키가 `yyyyMMdd`라 문자열 정렬이 곧 날짜 정렬이다.
  List<DayRecord> recentDescending({int? limit}) {
    final keys = _cache.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final k in limit == null ? keys : keys.take(limit)) _cache[k]!,
    ];
  }

  RecordStats get stats => RecordStats.of(_cache.values);

  /// 어제 운세의 적중을 물어볼 수 있으면 그 날짜 키를 준다.
  ///
  /// [lastOpenKey]는 **이번 세션 전의** 마지막 방문일이어야 한다. 어제 앱을
  /// 열지 않았다면 어제 운세를 본 적도 없으니 묻지 않는다. 설치 첫날에
  /// "어제 운세가 맞았나요?"를 묻는 것은 무의미하다.
  String? pendingPromptKey({
    required DateTime today,
    required String? lastOpenKey,
  }) {
    final yesterday = dayKey(today.subtract(const Duration(days: 1)));
    if (lastOpenKey != yesterday) return null;
    if (_cache[yesterday]?.hit != null) return null;
    return yesterday;
  }

  // ── 쓰기 ───────────────────────────────────────────────────

  Future<void> setHit(String key, Hit? hit, {int? total}) => _update(
        key,
        (existing) => DayRecord(
          key: key,
          hit: hit,
          diary: existing?.diary,
          total: existing == null ? total : existing.total,
          missions: existing?.missions ?? const {},
        ),
      );

  /// 빈 문자열을 넣으면 일기를 지운다.
  Future<void> setDiary(String key, String text, {int? total}) async {
    final trimmed = text.trim();
    final clamped = trimmed.length > diaryMaxLength
        ? trimmed.substring(0, diaryMaxLength)
        : trimmed;

    await _update(
      key,
      (existing) => DayRecord(
        key: key,
        hit: existing?.hit,
        diary: clamped.isEmpty ? null : clamped,
        total: existing == null ? total : existing.total,
        missions: existing?.missions ?? const {},
      ),
    );
  }

  /// 상세 운세의 작은 미션 [index]를 해냈는지 표시한다.
  Future<void> setMission(String key, int index, bool done, {int? total}) {
    if (index < 0 || index >= DayRecord.missionCount) {
      throw RangeError.range(index, 0, DayRecord.missionCount - 1, 'index');
    }
    return _update(key, (existing) {
      final missions = {...?existing?.missions};
      done ? missions.add(index) : missions.remove(index);
      return DayRecord(
        key: key,
        hit: existing?.hit,
        diary: existing?.diary,
        total: existing == null ? total : existing.total,
        missions: missions,
      );
    });
  }
}
