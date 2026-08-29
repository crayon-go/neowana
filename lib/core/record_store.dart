import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/day_record.dart';
import '../data/record_stats.dart';
import 'day_key.dart';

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
  RecordStore._(this._sp);

  final SharedPreferences _sp;

  static RecordStore? _instance;
  static RecordStore get instance => _instance!;

  static const _kRecords = 'records_v1';

  /// 일기 길이 상한. 긴 글을 쓰는 앱이 아니고, 저장소가 무한히 커지는 것도 막는다.
  static const diaryMaxLength = 200;

  final Map<String, DayRecord> _cache = {};

  static Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    _instance = RecordStore._(sp).._load();
  }

  void _load() {
    final raw = _sp.getString(_kRecords);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      decoded.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          _cache[key] = DayRecord.fromJson(key, value);
        }
      });
    } catch (_) {
      // 형식이 깨졌으면 버린다. 기록을 살리려다 앱이 켜지지 않는 쪽이 더 나쁘다.
      _cache.clear();
    }
  }

  Future<void> _flush() => _sp.setString(
        _kRecords,
        jsonEncode({
          for (final r in _cache.values) r.key: r.toJson(),
        }),
      );

  // ── 읽기 ───────────────────────────────────────────────────

  DayRecord? get(String key) => _cache[key];

  /// 최근 기록부터. 날짜 키가 `yyyyMMdd`라 문자열 정렬이 곧 날짜 정렬이다.
  List<DayRecord> recentDescending({int limit = 90}) {
    final keys = _cache.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final k in keys.take(limit)) _cache[k]!,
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

  Future<void> setHit(String key, Hit hit, {int? total}) async {
    _cache[key] = (_cache[key] ?? DayRecord(key: key))
        .copyWith(hit: hit, total: total);
    await _flush();
  }

  /// 빈 문자열을 넣으면 일기를 지운다.
  Future<void> setDiary(String key, String text, {int? total}) async {
    final trimmed = text.trim();
    final clamped = trimmed.length > diaryMaxLength
        ? trimmed.substring(0, diaryMaxLength)
        : trimmed;

    final existing = _cache[key] ?? DayRecord(key: key);
    final updated = DayRecord(
      key: key,
      hit: existing.hit,
      diary: clamped.isEmpty ? null : clamped,
      total: total ?? existing.total,
    );

    if (updated.isEmpty && updated.total == null) {
      _cache.remove(key);
    } else {
      _cache[key] = updated;
    }
    await _flush();
  }
}
