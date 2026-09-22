import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// GDPR/UMP 동의 처리.
///
/// EEA·영국 사용자에게 동의 폼을 띄우지 않으면 해당 지역 광고 수익이 사실상
/// 0이 되고, Google 정책 위반으로 계정 경고를 받는다. 한국만 대상이어도
/// 넣어두는 것이 맞다 — 여행 중 접속이나 VPN 사용자가 존재하고,
/// 나중에 글로벌 출시할 때 손댈 일이 없어진다.
class ConsentManager {
  ConsentManager._();

  static final _canRequestAds = ValueNotifier(false);
  static ValueListenable<bool> get canRequestAds => _canRequestAds;
  static Future<void>? _form;
  static Future<void>? _pending;
  static bool _privacyPending = false;
  static int _generation = 0;

  /// 실패하거나 미완료이면 광고만 보류하고 앱은 계속 사용한다.
  static Future<void> gather() => _pending ?? _start(privacy: false);

  static Future<void> _start({required bool privacy}) {
    final generation = ++_generation;
    _canRequestAds.value = false;
    _privacyPending = privacy;
    final previousForm = _form;
    var timedOut = false;

    Future<void> run() async {
      try {
        // 폼만 직렬화한다. 응답 없는 정보 조회가 개인정보 옵션을 막으면 안 된다.
        if (previousForm != null) await previousForm;
        if (generation != _generation) return;
        FormError? formError;
        var showForm = privacy;
        if (!privacy) {
          final updated = Completer<void>();
          ConsentInformation.instance.requestConsentInfoUpdate(
            ConsentRequestParameters(),
            () => updated.complete(),
            (error) => updated.completeError(error),
          );
          await updated.future;
          if (generation != _generation) return;
          showForm = await ConsentInformation.instance.isConsentFormAvailable();
          if (generation != _generation) return;
        }
        if (showForm) {
          final form = privacy
              ? ConsentForm.showPrivacyOptionsForm((error) => formError = error)
              : ConsentForm.loadAndShowConsentFormIfRequired(
                  (error) => formError = error);
          _form = form;
          try {
            await form;
          } finally {
            if (identical(_form, form)) _form = null;
            if (timedOut && generation == _generation) {
              _pending = null;
              _privacyPending = false;
            }
          }
        }
        if (formError != null) throw formError!;
        if (generation != _generation) return;
        final allowed = await ConsentInformation.instance.canRequestAds();
        if (generation == _generation) _canRequestAds.value = allowed;
      } catch (error) {
        if (generation == _generation) _canRequestAds.value = false;
        debugPrint('동의 처리 실패: $error');
      } finally {
        if (generation == _generation) {
          _pending = null;
          _privacyPending = false;
        }
      }
    }

    // 늦은 완료는 재평가하되, 조회가 멈췄다면 명시적 재시도를 허용한다.
    // 폼은 사용자가 읽는 중일 수 있어 콜백 전에는 중복 표시하지 않는다.
    return _pending = run().timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        timedOut = true;
        if (generation == _generation && _form == null) {
          _pending = null;
          _privacyPending = false;
        }
        debugPrint('동의 처리 타임아웃: 광고 보류');
      },
    );
  }

  /// EEA 사용자는 동의를 철회할 수 있어야 한다 (정책 요구사항).
  /// 설정 화면에서 이 값이 true일 때만 메뉴를 노출한다.
  static Future<bool> isPrivacyOptionsRequired() async {
    final status =
        await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
    return status == PrivacyOptionsRequirementStatus.required;
  }

  static Future<void> showPrivacyOptions() =>
      _privacyPending ? _pending! : _start(privacy: true);
}
