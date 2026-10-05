import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/profile.dart';
import 'lang.dart';

enum ContactOpKind { create, update, delete, repair }

class ContactLocalException implements Exception {
  const ContactLocalException(this.message, [this.cause]);
  final String message;
  final Object? cause;
  @override
  String toString() => message;
}

class ContactPendingException implements Exception {
  const ContactPendingException(this.pending);
  final ContactOp pending;
  @override
  String toString() => tr('이전 저장 결과 먼저 확인해 주세요. 입력한 내용은 아직 저장하지 않았어요.');
}

/// JSON-safe selected source fields, including absence, not a normalized Profile.
const contactProfileFields = [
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

Map<String, dynamic> contactSource(Map<String, dynamic> raw) => {
      for (final key in contactProfileFields)
        if (raw.containsKey(key)) key: raw[key],
    };

/// Also compares native Firestore snapshot values without JSON conversion.
bool sameContactData(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every(
            (key) => b.containsKey(key) && sameContactData(a[key], b[key]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!sameContactData(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is double && b is double && a.isNaN && b.isNaN) return true;
  return a == b;
}

/// Recovery capacity only, not lifecycle/CAS safety or delete eligibility.
/// Pass the full source document, not contactSource(raw).
bool contactRecoveryCanAppend(Map<String, dynamic> raw) {
  if (!raw.containsKey('contactRecovery')) return true;
  final prior = raw['contactRecovery'];
  if (prior is! List ||
      prior.length > 3 ||
      prior.any((entry) =>
          entry is! Map ||
          entry.keys.any((key) => key is! String) ||
          entry.containsKey('contactRecovery'))) {
    return false;
  }
  final original = Map<String, dynamic>.of(raw)..remove('contactRecovery');
  return prior.length < 3 ||
      prior.any((entry) => sameContactData(entry, original));
}

bool validContactId(String id) =>
    id.isNotEmpty &&
    id.length <= 1500 &&
    !id.contains('/') &&
    id != '.' &&
    id != '..' &&
    !(id.startsWith('__') && id.endsWith('__'));

/// Immutable journal entry. No profile values are included in its UI label.
class ContactOp {
  ContactOp({
    required this.uid,
    required this.id,
    required this.contactId,
    required this.kind,
    Map<String, dynamic>? profile,
    this.expectedVersion,
    Map<String, dynamic>? expectedRaw,
  })  : profile = profile == null ? null : _freeze(profile),
        expectedRaw = expectedRaw == null ? null : _freeze(expectedRaw) {
    if (uid.isEmpty ||
        !validContactId(id) ||
        !validContactId(contactId) ||
        (kind == ContactOpKind.create &&
            (expectedVersion != null || expectedRaw != null)) ||
        (kind != ContactOpKind.create &&
            (expectedVersion == null ||
                expectedVersion! < 0 ||
                expectedRaw == null)) ||
        (kind == ContactOpKind.delete ? profile != null : profile == null)) {
      throw const FormatException('Invalid contact operation');
    }
    if (profile != null) {
      final parsed = Profile.fromJson(profile);
      if (!parsed.isValid || !sameContactData(profile, parsed.toJson())) {
        throw const FormatException('Invalid contact operation profile');
      }
    }
    if (expectedRaw != null &&
        !expectedRaw.keys.every(contactProfileFields.contains)) {
      throw const FormatException('Invalid contact source fields');
    }
    if (jsonEncode(toJson()).length > 16384) {
      throw const FormatException('Contact operation too large');
    }
  }

  static Map<String, dynamic> _freeze(Map<String, dynamic> value) {
    Object? freeze(Object? v) {
      if (v is Map<String, dynamic>) {
        return Map<String, dynamic>.unmodifiable(
            v.map((k, x) => MapEntry(k, freeze(x))));
      }
      if (v is List) return List<Object?>.unmodifiable(v.map(freeze));
      if (v == null || v is String || v is bool || (v is num && v.isFinite)) {
        return v;
      }
      throw const FormatException(
          'Contact source must contain only JSON values');
    }

    // Reject non-JSON source fields rather than silently losing a job.
    return freeze(value) as Map<String, dynamic>;
  }

  final String uid;
  final String id;
  final String contactId;
  final ContactOpKind kind;
  final Map<String, dynamic>? profile;
  final int? expectedVersion;
  final Map<String, dynamic>? expectedRaw;
  String get label => switch (kind) {
        ContactOpKind.create => tr('지인 등록 결과 확인'),
        ContactOpKind.update => tr('지인 수정 결과 확인'),
        ContactOpKind.delete => tr('지인 삭제 결과 확인'),
        ContactOpKind.repair => tr('지인 정보 복구 결과 확인'),
      };

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'id': id,
        'contactId': contactId,
        'kind': kind.name,
        'profile': profile,
        'expectedVersion': expectedVersion,
        'expectedRaw': expectedRaw,
      };

  factory ContactOp.fromJson(Map<String, dynamic> json) {
    if (json.length != 7 ||
        !json.keys.every([
          'uid',
          'id',
          'contactId',
          'kind',
          'profile',
          'expectedVersion',
          'expectedRaw',
        ].contains)) {
      throw const FormatException('Invalid contact journal schema');
    }
    return ContactOp(
      uid: json['uid'] as String,
      id: json['id'] as String,
      contactId: json['contactId'] as String,
      kind: ContactOpKind.values.byName(json['kind'] as String),
      profile: json['profile'] as Map<String, dynamic>?,
      expectedVersion: json['expectedVersion'] as int?,
      expectedRaw: json['expectedRaw'] as Map<String, dynamic>?,
    );
  }

  bool sameInput(ContactOp other) =>
      uid == other.uid &&
      contactId == other.contactId &&
      kind == other.kind &&
      expectedVersion == other.expectedVersion &&
      sameContactData(profile, other.profile) &&
      sameContactData(expectedRaw, other.expectedRaw);
}

/// Explicit retry only. Login/open never sends journal entries to Firestore.
/// One canonical committed snapshot and write queue per UID per preferences instance.
class ContactOutbox {
  ContactOutbox._(this._sp, this.uid);
  final SharedPreferences _sp;
  final String uid;
  static const maxPending = 50;
  static String storageKey(String uid) =>
      'contact_outbox_v1::${Uri.encodeComponent(uid)}';
  static SharedPreferences? _registryPreferences;
  static final _stores = <String, Future<ContactOutbox>>{};

  static Future<ContactOutbox> open(String uid) async {
    if (uid.isEmpty) throw ArgumentError.value(uid, 'uid');
    final sp = await SharedPreferences.getInstance();
    if (!identical(sp, _registryPreferences)) {
      _registryPreferences = sp;
      _stores.clear();
    }
    return _stores.putIfAbsent(uid, () async {
      final store = ContactOutbox._(sp, uid);
      store._load();
      return store;
    });
  }

  List<ContactOp> _pending = const [];
  Future<void> _writes = Future<void>.value();
  final _changes = ValueNotifier<int>(0);

  /// Subscribe only for the current UID; late A acknowledgements notify A, never B.
  ValueListenable<int> get changes => _changes;
  List<ContactOp> get pending => _pending;
  Object? get corruption => _corruption;
  Object? _corruption;
  Object? get preservedRaw => _preservedRaw;
  Object? _preservedRaw;

  void _load() {
    final raw = _sp.get(storageKey(uid));
    if (raw == null) return;
    try {
      final entries = jsonDecode(raw as String) as List;
      final ops = entries
          .map((e) => ContactOp.fromJson(e as Map<String, dynamic>))
          .toList();
      if (ops.length > maxPending ||
          ops.any((e) => e.uid != uid) ||
          ops.map((e) => e.contactId).toSet().length != ops.length ||
          ops.map((e) => e.id).toSet().length != ops.length) {
        throw const FormatException('Invalid contact journal');
      }
      _pending = List.unmodifiable(ops);
    } catch (error) {
      _corruption = error;
      _preservedRaw =
          raw; // Fail closed; never overwrite or prune unreadable jobs.
    }
  }

  Future<T> _queue<T>(Future<T> Function() action) {
    final result = _writes.then((_) {
      if (_corruption != null) {
        throw ContactLocalException(
            tr('저장 대기 기록을 읽을 수 없어요. 원본을 보존했으니 고객지원에 문의해 주세요.'), _corruption);
      }
      return action();
    });
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> _save(List<ContactOp> entries) async {
    try {
      if (!await _sp.setString(storageKey(uid),
          jsonEncode(entries.map((e) => e.toJson()).toList()))) {
        throw ContactLocalException(tr('지인 저장 대기 기록을 기기에 저장하지 못했어요.'));
      }
    } catch (error) {
      if (error is ContactLocalException) rethrow;
      throw ContactLocalException(tr('지인 저장 대기 기록을 기기에 저장하지 못했어요.'), error);
    }
    _pending = List.unmodifiable(entries);
    _changes.value++;
  }

  Future<ContactOp> put(ContactOp op) => _queue(() async {
        if (op.uid != uid) throw ArgumentError('Contact account mismatch');
        for (final old in _pending) {
          if (old.contactId == op.contactId) {
            if (old.sameInput(op)) return old;
            throw ContactPendingException(old);
          }
          if (old.id == op.id) throw ArgumentError('Duplicate mutation ID');
        }
        if (_pending.length >= maxPending) {
          throw ContactLocalException(
              tr('저장 결과 확인이 필요한 지인이 50명이에요. 먼저 대기 중인 결과를 확인해 주세요.'));
        }
        await _save([..._pending, op]);
        return op;
      });

  /// Repository only: acknowledge after a server receipt or proven terminal result.
  Future<void> acknowledge(ContactOp op) => _queue(() async {
        if (op.uid != uid) throw ArgumentError('Contact account mismatch');
        final matching = _pending.where((e) => e.id == op.id).toList();
        if (matching.isEmpty) return;
        if (!matching.single.sameInput(op)) {
          throw ArgumentError('Contact operation mismatch');
        }
        await _save(_pending.where((e) => e.id != op.id).toList());
      });
}
