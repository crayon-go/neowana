import 'dart:convert';

import '../../core/lang.dart';
import '../profile.dart';
import '../saju_card.dart';

/// Only profile fields participate in recovery and legacy concurrency checks.
class RemoteProfile {
  RemoteProfile._({
    required this.exists,
    required this.raw,
    required this.revision,
    this.profile,
    this.error,
    this._card,
  });

  static const fields = [
    'name',
    'birth',
    'gender',
    'birthHour',
    'birthMinute',
    'lunar',
    'leapMonth',
    'birthTimeNeedsReview',
    // 일본 출생만 적는다(한국은 없음). 빠뜨리면 일본 출생 프로필이 한국으로 읽혀 카드를 다시 쓴다.
    'birthCountry',
  ];

  factory RemoteProfile.fromData(Map<String, dynamic>? data) {
    if (data == null) {
      return RemoteProfile._(exists: false, raw: const {}, revision: 0);
    }
    final raw = Map<String, dynamic>.unmodifiable({
      for (final field in fields)
        if (data.containsKey(field)) field: data[field],
    });
    final value = data['profileRevision'];
    final revision = !data.containsKey('profileRevision')
        ? 0
        : value is int && value >= 0
            ? value
            : null;
    Profile? profile;
    String? error;
    try {
      fingerprint(raw);
      profile = Profile.fromJson(raw);
      error = profile.validationError;
    } catch (_) {
      error = tr('서버 프로필 형식을 확인하고 다시 입력해 주세요.');
    }
    if (revision == null) error = tr('서버 프로필 버전을 확인할 수 없어요.');
    return RemoteProfile._(
      exists: true,
      raw: raw,
      revision: revision,
      profile: profile,
      error: error,
      card: data['card'],
    );
  }

  final bool exists;
  final Map<String, dynamic> raw;
  final int? revision;
  final Profile? profile;
  final String? error;
  final Object? _card;
  bool get isValid => exists && profile != null && error == null;
  bool get cardNeedsRepair =>
      isValid && !_sameValue(_card, SajuCard.of(profile!).toJson());

  static bool _sameValue(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys
              .every((key) => b.containsKey(key) && _sameValue(a[key], b[key]));
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_sameValue(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  bool matches(Profile other) =>
      isValid && fingerprint(profile!.toJson()) == fingerprint(other.toJson());

  /// Reject SDK objects/non-JSON values instead of coercing recovery data.
  static String fingerprint(Map<String, dynamic> raw) {
    Object? canonical(Object? value) {
      if (value == null || value is String || value is bool) return value;
      if (value is num && value.isFinite) return value;
      if (value is List) return value.map(canonical).toList();
      if (value is Map && value.keys.every((key) => key is String)) {
        final keys = value.keys.cast<String>().toList()..sort();
        return {for (final key in keys) key: canonical(value[key])};
      }
      throw const FormatException('Profile contains non-JSON data');
    }

    return jsonEncode(canonical({
      for (final field in fields)
        if (raw.containsKey(field)) field: raw[field],
    }));
  }
}

class ProfileConflictException implements Exception {
  const ProfileConflictException(this.remote);
  final RemoteProfile remote;

  @override
  String toString() => 'Profile changed on the server; choose a version.';
}
