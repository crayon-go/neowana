import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:play_install_referrer/play_install_referrer.dart';

import '../data/compat_challenge.dart';
import '../data/remote/invite_repo.dart';
import 'prefs.dart';

/// 스토어 링크의 referrer에 실어 보낸 초대코드. Play가 설치 후 앱에 그대로 돌려준다.
class InstallInvite {
  InstallInvite._();
  static final instance = InstallInvite._();

  static const _store =
      'https://play.google.com/store/apps/details?id=com.mintchoco.neowana';

  /// utm_source는 Play Console 사용자 획득 보고서에 유입 경로로 잡힌다.
  static String storeLink({
    required String source,
    String? invite,
    Map<String, String> extra = const {},
  }) {
    final referrer = Uri(queryParameters: {
      'utm_source': source,
      if (invite != null) 'invite': invite,
      ...extra,
    }).query;
    return '$_store&referrer=${Uri.encodeComponent(referrer)}';
  }

  static String? parse(String? referrer) {
    if (referrer == null) return null;
    try {
      final code = InviteRepo.normalize(
          Uri.splitQueryString(referrer)['invite'] ?? '');
      return InviteRepo.isValidCode(code) ? code : null;
    } catch (_) {
      return null;
    }
  }

  static CompatChallenge? parseChallenge(String? referrer) {
    if (referrer == null) return null;
    try {
      return CompatChallenge.fromQuery(
        Uri.splitQueryString(referrer),
        invite: parse(referrer),
      );
    } catch (_) {
      return null;
    }
  }

  final _pending = ValueNotifier<String?>(null);
  ValueListenable<String?> get pending => _pending;

  final _challenge = ValueNotifier<CompatChallenge?>(null);

  /// 설치 링크로 받은 궁합 도전장. 초대코드와 달리 연결 뒤에도 지우지 않는다.
  ValueListenable<CompatChallenge?> get challenge => _challenge;
  bool _challengeLanded = false;

  static CompatChallenge? _storedChallenge() {
    final raw = Prefs.instance.installChallenge;
    if (raw == null || raw.isEmpty) return null;
    try {
      return CompatChallenge.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// 한 번 확인한 설치는 다시 묻지 않는다. 읽기에 실패하면 다음 실행에 다시 시도한다.
  Future<void> capture({Future<String?> Function()? read}) async {
    final stored = Prefs.instance.installInvite;
    if (stored != null) {
      _pending.value = stored.isEmpty ? null : stored;
      _challenge.value = _storedChallenge();
      return;
    }
    if (read == null && defaultTargetPlatform != TargetPlatform.android) return;
    final String? referrer;
    try {
      referrer = await (read ?? _readPlay)();
    } catch (_) {
      return;
    }
    final code = parse(referrer) ?? '';
    final challenge = parseChallenge(referrer);
    // 초대코드 저장이 '확인 끝' 표시라 도전장을 먼저 남긴다.
    if (challenge != null) {
      await Prefs.instance.setInstallChallenge(jsonEncode(challenge.toJson()));
    }
    await Prefs.instance.setInstallInvite(code);
    _pending.value = code.isEmpty ? null : code;
    _challenge.value = challenge;
  }

  static Future<String?> _readPlay() async =>
      (await PlayInstallReferrer.installReferrer).installReferrer;

  /// 도전장을 받아 설치했으면 첫 화면에서 결과를 한 번 띄운다.
  CompatChallenge? takeChallengeLanding() {
    final c = _challenge.value;
    // 저장은 비동기라 끝나기 전 두 번 불려도 한 번만 띄우도록 메모리에도 남긴다.
    if (c == null || _challengeLanded || Prefs.instance.installChallengeLanded) {
      return null;
    }
    _challengeLanded = true;
    Prefs.instance.markInstallChallengeLanded().ignore();
    return c;
  }

  /// 초대받아 설치한 첫 화면만 인연 탭으로 연다. 도전장은 결과 화면이 먼저다.
  bool takeLanding() {
    if (_challenge.value != null) return false;
    if (_pending.value == null || Prefs.instance.installInviteLanded) {
      return false;
    }
    Prefs.instance.markInstallInviteLanded().ignore();
    return true;
  }

  Future<void> consume() async {
    if (_pending.value == null) return;
    _pending.value = null;
    await Prefs.instance.setInstallInvite('');
  }

  @visibleForTesting
  void reset() {
    _pending.value = null;
    _challenge.value = null;
    _challengeLanded = false;
  }
}
