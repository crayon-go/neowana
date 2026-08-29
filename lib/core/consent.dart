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

  /// 광고 초기화 *전에* 호출해야 한다.
  /// 동의 정보를 못 받아도 앱은 계속 동작한다 (비개인화 광고로 fallback).
  static Future<void> gather() async {
    final completer = Completer<void>();
    void finish() {
      if (!completer.isCompleted) completer.complete();
    }

    final params = ConsentRequestParameters(
      // 디버그에서 EEA 사용자를 흉내내려면 아래를 사용한다.
      // consentDebugSettings: ConsentDebugSettings(
      //   debugGeography: DebugGeography.debugGeographyEea,
      //   testIdentifiers: ['이_기기의_해시_ID'],
      // ),
    );

    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () async {
        if (await ConsentInformation.instance.isConsentFormAvailable()) {
          ConsentForm.loadAndShowConsentFormIfRequired((error) {
            if (error != null) debugPrint('동의 폼 실패: ${error.message}');
            finish();
          });
        } else {
          finish();
        }
      },
      (error) {
        debugPrint('동의 정보 갱신 실패: ${error.message}');
        finish();
      },
    );

    // 동의 폼 때문에 앱 시작이 무한정 막히면 안 된다.
    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => debugPrint('동의 처리 타임아웃 — 계속 진행'),
    );
  }

  /// EEA 사용자는 동의를 철회할 수 있어야 한다 (정책 요구사항).
  /// 설정 화면에서 이 값이 true일 때만 메뉴를 노출한다.
  static Future<bool> isPrivacyOptionsRequired() async {
    final status = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
    return status == PrivacyOptionsRequirementStatus.required;
  }

  static Future<void> showPrivacyOptions() {
    final completer = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((error) {
      if (error != null) debugPrint('개인정보 옵션 폼 실패: ${error.message}');
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }
}
