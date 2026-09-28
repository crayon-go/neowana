import 'package:flutter/foundation.dart';
import 'package:play_install_referrer/play_install_referrer.dart';

import '../data/remote/invite_repo.dart';
import 'prefs.dart';

/// 스토어 링크의 referrer에 실어 보낸 초대코드. Play가 설치 후 앱에 그대로 돌려준다.
class InstallInvite {
  InstallInvite._();
  static final instance = InstallInvite._();

  static const _store =
      'https://play.google.com/store/apps/details?id=com.mintchoco.neowana';

  /// utm_source는 Play Console 사용자 획득 보고서에 유입 경로로 잡힌다.
  static String storeLink({required String source, String? invite}) {
    final referrer = Uri(queryParameters: {
      'utm_source': source,
      if (invite != null) 'invite': invite,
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

  final _pending = ValueNotifier<String?>(null);
  ValueListenable<String?> get pending => _pending;

  /// 한 번 확인한 설치는 다시 묻지 않는다. 읽기에 실패하면 다음 실행에 다시 시도한다.
  Future<void> capture({Future<String?> Function()? read}) async {
    final stored = Prefs.instance.installInvite;
    if (stored != null) {
      _pending.value = stored.isEmpty ? null : stored;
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
    await Prefs.instance.setInstallInvite(code);
    _pending.value = code.isEmpty ? null : code;
  }

  static Future<String?> _readPlay() async =>
      (await PlayInstallReferrer.installReferrer).installReferrer;

  /// 초대받아 설치한 첫 화면만 인연 탭으로 연다.
  bool takeLanding() {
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
  void reset() => _pending.value = null;
}
