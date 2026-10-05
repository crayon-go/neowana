import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../data/profile.dart';
import '../data/remote/connection_repo.dart';
import '../data/remote/user_repo.dart';
import 'lang.dart';
import 'prefs.dart';
import 'record_store.dart';

/// Owns account selection, server-first restoration and explicit conflict choice.
class ProfileSession extends ChangeNotifier {
  ProfileSession({
    Prefs? prefs,
    UserRepo? repo,
    String? Function()? currentUid,
    this._authChanges,
    Future<void> Function(String? uid)? initRecords,
    Future<void> Function(Profile profile)? syncCard,
    this.propagationTimeout = const Duration(seconds: 12),
  })  : _providedPrefs = prefs,
        _repo = repo ?? UserRepo.instance,
        _currentUid =
            currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid),
        _initRecords =
            initRecords ?? ((uid) => RecordStore.init(accountUid: uid)),
        _syncCard = syncCard ?? ConnectionRepo.instance.syncMyCard;

  static final instance = ProfileSession();

  final Prefs? _providedPrefs;
  Prefs get _prefs => _providedPrefs ?? Prefs.instance;
  final UserRepo _repo;
  final String? Function() _currentUid;
  final Stream<String?>? _authChanges;
  final Future<void> Function(String?) _initRecords;
  final Future<void> Function(Profile) _syncCard;
  final Duration propagationTimeout;
  StreamSubscription<String?>? _subscription;
  Future<void> _pending = Future<void>.value();
  bool _started = false;
  bool _disposed = false;
  int _generation = 0;
  bool _recordsReady = false;
  String? _recordsUid;
  String? _uid;
  bool _loading = false;
  bool _initialized = false;
  bool _offline = false;
  bool _hasConflict = false;
  String? _error;
  String? _notice;
  Profile? _profile;
  RemoteProfile? _remote;

  String? get uid => _uid;
  bool get loading => _loading;
  bool get initialized => _initialized;
  bool get offline => _offline;
  bool get hasConflict => _hasConflict;
  String? get error => _error;
  String? get notice => _notice;
  bool get _scopeMatches =>
      _started &&
      !_disposed &&
      _currentUid() == _uid &&
      _prefs.activeUid == _uid;
  Profile? get profile => _scopeMatches && !_loading ? _profile : null;
  Profile? get cachedProfile => _scopeMatches ? _prefs.profile : null;
  RemoteProfile? get remoteProfile => _scopeMatches ? _remote : null;
  bool get needsProfile =>
      !_loading &&
      _scopeMatches &&
      (_uid == null ? _profile == null : _remote?.exists == false);
  bool get canUseSocial =>
      profile != null &&
      _uid != null &&
      !_offline &&
      !_hasConflict &&
      _error == null &&
      _remote?.isValid == true &&
      !_prefs.profileNeedsSync;

  /// Current user is handled even if the auth stream never emits initially.
  Future<void> start() {
    if (_disposed) throw StateError('ProfileSession is disposed');
    if (_started) return _pending;
    _started = true;
    _subscription = (_authChanges ??
            FirebaseAuth.instance.authStateChanges().map((user) => user?.uid))
        .listen((emittedUid) {
      final next = _currentUid();
      if (emittedUid != _uid || next != _uid) unawaited(_select(next));
    }, onError: (Object _) {
      if (_disposed) return;
      _generation++;
      _loading = false;
      _initialized = true;
      _profile = null;
      _remote = null;
      _error = tr('로그인 상태를 확인하지 못했어요. 다시 시도해 주세요.');
      notifyListeners();
    });
    return _select(_currentUid());
  }

  Future<void> _select(String? next) {
    final generation = ++_generation;
    _uid = next;
    _profile = null;
    _remote = null;
    _initialized = false;
    _hasConflict = false;
    return _run(generation, () => _restore(generation));
  }

  bool _active(int generation) =>
      !_disposed && generation == _generation && _currentUid() == _uid;

  // Includes scope preparation: an older asynchronous RecordStore.init must
  // finish before a newer scope can replace the global RecordStore instance.
  Future<void> _run(int generation, Future<void> Function() operation,
      {bool reportFailure = false}) {
    if (!_active(generation)) return Future<void>.value();
    _loading = true;
    _error = null;
    _notice = null;
    _offline = false;
    notifyListeners();
    final result = _pending.then((_) async {
      if (!_active(generation)) {
        if (!_disposed && generation == _generation) {
          unawaited(_select(_currentUid()));
        }
        return;
      }
      _loading = true;
      _error = null;
      _notice = null;
      _offline = false;
      try {
        await _prepare(generation);
        if (!_active(generation)) return;
        await operation();
      } catch (failure) {
        if (!_active(generation)) return;
        if (failure is ProfileConflictException) {
          _remote = failure.remote;
          _hasConflict = true;
          _profile = _validCache;
          _error = tr('서버와 기기의 프로필이 달라요. 사용할 프로필을 선택해 주세요.');
        } else {
          _offline = failure is TimeoutException ||
              (failure is FirebaseException &&
                  ['unavailable', 'deadline-exceeded'].contains(failure.code));
          _profile = _offline ? _validCache : null;
          _error = _offline
              ? tr('서버에 연결하지 못했어요. 같은 계정의 기기 저장본만 사용합니다.')
              : failure is FormatException
                  ? failure.message
                  : tr('프로필을 확인하거나 저장하지 못했어요. 다시 시도해 주세요.');
        }
        if (reportFailure) rethrow;
      } finally {
        if (_active(generation)) {
          _loading = false;
          _initialized = true;
          notifyListeners();
        } else if (!_disposed && generation == _generation) {
          // currentUser can change before its stream notification arrives.
          unawaited(_select(_currentUid()));
        }
      }
    });
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Profile? get _validCache =>
      _scopeMatches && _prefs.profileError == null ? _prefs.profile : null;

  Future<void> _prepare(int generation) async {
    if (_prefs.activeUid != _uid) {
      await _prefs.activateAccount(_uid);
      if (!_active(generation)) return;
    }
    if (!_recordsReady || _recordsUid != _uid) {
      final next = _uid;
      await _initRecords(next);
      _recordsUid = next;
      _recordsReady = true;
      if (!_active(generation)) return;
    }
  }

  /// Restore failures are exposed through state, not unhandled stream errors.
  Future<void> refresh() {
    if (!_started) return start();
    if (_uid != _currentUid()) return _select(_currentUid());
    final generation = _generation;
    return _run(generation, () => _restore(generation));
  }

  Future<void> _restore(int generation) async {
    if (_uid == null) {
      _profile = _validCache;
      _error = _prefs.profileError;
      return;
    }
    final fresh = await _repo.fetchProfile(_uid!);
    if (!_active(generation)) return;
    _remote = fresh;
    final local = _prefs.profile;
    if (_prefs.profileNeedsSync && local != null) {
      if (fresh.matches(local)) {
        await _accept(generation, fresh);
      } else if (fresh.isValid &&
          local.isValid &&
          fresh.revision != null &&
          fresh.revision! > 0 &&
          _prefs.profileRevision == fresh.revision &&
          !_hasConflict) {
        await _commit(generation, local, fresh);
      } else {
        throw ProfileConflictException(fresh);
      }
      return;
    }
    await _accept(generation, fresh);
  }

  Future<void> _accept(int generation, RemoteProfile fresh) async {
    if (!fresh.exists) {
      _profile = null;
      _hasConflict = false;
      return;
    }
    if (fresh.isValid) {
      if (fresh.cardNeedsRepair) {
        await _commit(generation, fresh.profile!, fresh);
        return;
      }
      await _prefs.cacheServerProfile(fresh.profile!, revision: fresh.revision);
    } else {
      // Preserve even malformed field types; never substitute a guest profile.
      RemoteProfile.fingerprint(fresh.raw);
      await _prefs.cacheServerProfileData(fresh.raw, revision: fresh.revision);
    }
    if (!_active(generation)) return;
    _hasConflict = false;
    _profile = fresh.isValid ? fresh.profile : null;
    _error = fresh.error;
    if (fresh.isValid) await _propagate(generation, fresh.profile!);
  }

  /// Explicit edits persist first; failures update [error] and are rethrown.
  /// Pass the snapshot captured when opening a form, not the latest refresh.
  Future<void> save(Profile p, {RemoteProfile? baseline}) {
    final generation = _generation;
    return _run(generation, () async {
      final validation = p.validationError;
      if (validation != null) throw FormatException(validation);
      final source = baseline ?? _remote;
      final baseRevision = baseline != null
          ? baseline.revision
          : source?.exists == false
              ? 0
              : _prefs.profileNeedsSync
                  ? _prefs.profileRevision
                  : source?.revision ?? _prefs.profileRevision;
      await _prefs.saveProfile(p, revision: baseRevision);
      if (!_active(generation)) return;
      if (_uid == null) {
        _profile = p;
        return;
      }
      final fresh = await _repo.fetchProfile(_uid!);
      if (!_active(generation)) return;
      _remote = fresh;
      if (fresh.matches(p)) {
        await _accept(generation, fresh);
      } else if (!fresh.exists && (source == null || !source.exists)) {
        await _commit(generation, p, fresh, allowCreate: true);
      } else if (_hasConflict ||
          !fresh.exists ||
          source?.exists == false ||
          baseRevision == null ||
          fresh.revision != baseRevision ||
          (baseRevision == 0 &&
              (source == null ||
                  RemoteProfile.fingerprint(source.raw) !=
                      RemoteProfile.fingerprint(fresh.raw)))) {
        throw ProfileConflictException(fresh);
      } else {
        await _commit(generation, p, source ?? fresh);
      }
    }, reportFailure: true);
  }

  Future<void> _commit(int generation, Profile p, RemoteProfile baseline,
      {bool allowCreate = false, bool rebase = false}) async {
    if (baseline.revision == null) throw ProfileConflictException(baseline);
    RemoteProfile.fingerprint(baseline.raw);
    if (baseline.exists && (_hasConflict || !baseline.isValid)) {
      await _prefs.preserveProfileSource(baseline.raw,
          revision: baseline.revision);
      if (!_active(generation)) return;
    }
    if (rebase) {
      await _prefs.saveProfile(p, revision: baseline.revision);
      if (!_active(generation)) return;
    }
    final committed = await _repo.saveProfile(p,
        expectedUid: _uid!,
        expectedRevision: baseline.revision!,
        expectedRaw: baseline.raw,
        allowCreate: allowCreate);
    if (!_active(generation)) return;
    _remote = committed;
    await _accept(generation, committed);
  }

  Future<void> useServerProfile() {
    final generation = _generation;
    return _run(generation, () async {
      if (_uid == null) return;
      final fresh = await _repo.fetchProfile(_uid!);
      if (!_active(generation)) return;
      _remote = fresh;
      // A disappeared root is not permission to erase or upload a local draft.
      if (!fresh.exists) throw ProfileConflictException(fresh);
      await _accept(generation, fresh);
    }, reportFailure: true);
  }

  Future<void> keepLocalProfile() {
    final generation = _generation;
    return _run(generation, () async {
      if (_uid == null) return;
      final local = _prefs.profile;
      if (local == null || !local.isValid) {
        throw FormatException(tr('기기 프로필을 먼저 올바르게 입력해 주세요.'));
      }
      final fresh = await _repo.fetchProfile(_uid!);
      if (!_active(generation)) return;
      _remote = fresh;
      if (!fresh.exists || fresh.revision == null) {
        throw ProfileConflictException(fresh);
      }
      if (!fresh.matches(local)) _hasConflict = true;
      await _commit(generation, local, fresh, rebase: true);
    }, reportFailure: true);
  }

  Future<void> _propagate(int generation, Profile p) async {
    if (!_active(generation)) return;
    try {
      // Bound the session queue, not the native write's lifetime or outcome.
      await _syncCard(p).timeout(propagationTimeout);
    } catch (failure) {
      if (!_active(generation)) return;
      _notice = failure is TimeoutException
          ? tr('프로필은 저장됐지만 인연 카드 갱신 여부를 확인하지 못했어요. 새로고침하면 재시도합니다.')
          : tr('프로필은 저장됐지만 인연 카드 갱신에 실패했어요. 새로고침하면 재시도합니다.');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
