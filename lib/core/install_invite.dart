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
    final referrer = Uri(
      queryParameters: {
        'utm_source': source,
        if (invite != null) 'invite': invite,
        ...extra,
      },
    ).query;
    return '$_store&referrer=${Uri.encodeComponent(referrer)}';
  }

  static String? parse(String? referrer) {
    if (referrer == null) return null;
    try {
      final code = InviteRepo.normalize(
        Uri.splitQueryString(referrer)['invite'] ?? '',
      );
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

  /// 카카오톡 링크로 온 도전장. 설치 기록과 달리 이번에 한 번 바로 띄운다.
  bool _challengeFromLink = false;
  bool _receivedLink = false;

  /// 카카오톡 링크로 초대코드가 왔다. 숫자가 바뀔 때마다 인연 탭으로 간다.
  final _linkInvites = ValueNotifier<int>(0);
  ValueListenable<int> get linkInvites => _linkInvites;

  /// 카카오톡 메시지의 '앱에서 보기'로 열렸다. 설치 링크의 referrer와 같은 질의가 온다.
  ///
  /// 이미 앱이 있는 사람이라 설치 기록(첫 실행 한 번)은 건드리지 않는다.
  void receiveLink(String query) {
    final challenge = parseChallenge(query);
    if (challenge != null) {
      _receivedLink = true;
      _challengeLanded = false;
      _challengeFromLink = true;
      _challenge.value = challenge;
      return;
    }
    final code = parse(query);
    if (code == null) return;
    _receivedLink = true;
    _pending.value = code;
    _linkLanding = true;
    _linkInvites.value++;
  }

  bool _linkLanding = false;

  /// 결과에서 '인연 맺기'를 선택한 도전장의 코드를 다음 입력 화면에 넘긴다.
  /// 링크 수신 이벤트는 발생시키지 않는다. 결과 화면이 닫힌 뒤 셸이 이동한다.
  void useChallengeInvite(CompatChallenge challenge) {
    final code = InviteRepo.normalize(challenge.invite ?? '');
    if (!InviteRepo.isValidCode(code)) return;
    _receivedLink = true;
    _pending.value = code;
  }

  /// 카카오톡 초대 링크로 열린 뒤 아직 인연 탭으로 가지 않았으면 true(한 번만).
  /// 앱이 링크로 처음 켜지면 첫 화면이 그려지기 전에 링크가 먼저 온다.
  bool takeLinkLanding() {
    final landing = _linkLanding;
    _linkLanding = false;
    return landing;
  }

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
      if (_receivedLink) return;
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
    // 기다리는 사이 카카오톡 링크로 받은 코드·도전장이 있으면 지우지 않는다.
    if (_receivedLink) return;
    if (code.isNotEmpty) _pending.value = code;
    if (challenge != null) _challenge.value = challenge;
  }

  static Future<String?> _readPlay() async =>
      (await PlayInstallReferrer.installReferrer).installReferrer;

  /// 도전장을 받아 설치했으면 첫 화면에서 결과를 한 번 띄운다.
  CompatChallenge? takeChallengeLanding() {
    final c = _challenge.value;
    if (c != null && _challengeFromLink) {
      _challengeFromLink = false;
      _challengeLanded = true;
      return c;
    }
    // 저장은 비동기라 끝나기 전 두 번 불려도 한 번만 띄우도록 메모리에도 남긴다.
    if (c == null ||
        _challengeLanded ||
        Prefs.instance.installChallengeLanded) {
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
    _challengeFromLink = false;
    _receivedLink = false;
    _linkLanding = false;
    _linkInvites.value = 0;
  }
}
