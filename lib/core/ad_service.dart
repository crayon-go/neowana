import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_ids.dart';

/// 광고 로딩·노출을 한 곳에서 관리한다.
///
/// 설계 원칙:
/// 1. 리워드 광고가 주 수익원이다 (eCPM이 배너의 5~10배). 사용자가 스스로
///    보겠다고 선택하는 광고이므로 리텐션도 해치지 않는다.
/// 2. 전면광고는 세션당 상한을 둔다. 탭 전환마다 띄우면 단기 수익은 오르지만
///    리텐션이 무너져 총수익은 오히려 감소한다.
/// 3. 앱 첫 실행 직후에는 절대 전면광고를 띄우지 않는다 (AdMob 정책 위반).
class AdService {
  AdService._();
  static final instance = AdService._();

  bool _initialized = false;
  final _readyCompleter = Completer<void>();

  /// SDK 초기화가 끝나면 완료된다.
  ///
  /// 초기화 전에 배너를 요청하면 적응형 크기 조회가 null을 돌려주고 요청도
  /// 조용히 버려진다. 홈 배너는 앱과 동시에 만들어지므로 이걸 기다리지 않으면
  /// 콜드 스타트마다 가장 노출이 긴 슬롯이 비어 있게 된다.
  Future<void> get ready => _readyCompleter.future;

  RewardedAd? _rewarded;
  bool _rewardedLoading = false;

  InterstitialAd? _interstitial;
  bool _interstitialLoading = false;

  /// 세션 내 전면광고 노출 횟수 상한
  static const _interstitialSessionCap = 2;
  int _interstitialShown = 0;

  /// 전면광고 요청 카운터 — n번마다 한 번만 실제로 띄운다
  int _interstitialTrigger = 0;
  static const _interstitialEveryN = 3;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    await MobileAds.instance.initialize();

    // 아동 대상 앱이 아님을 명시.
    // child로 잘못 설정하면 맞춤 광고가 차단되어 단가가 크게 떨어진다.
    // 반대로 실제 아동 대상 앱인데 unspecified로 두면 COPPA 위반이 된다.
    // 운세 앱은 성인 대상이므로 unspecified가 맞다.
    await MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(
        ageRestrictedTreatment: AgeRestrictedTreatment.unspecified,
        maxAdContentRating: MaxAdContentRating.pg,
        // 내 기기에서는 실 광고 단위여도 테스트 광고만 받는다.
        // 자세한 등록 방법은 AdIds.testDeviceIds 주석 참고.
        testDeviceIds: AdIds.testDeviceIds,
      ),
    );

    _readyCompleter.complete();

    // 미리 받아둔다. 사용자가 버튼을 누른 뒤 로딩을 시작하면 체감 대기가 길어
    // 이탈한다 = 수익 손실.
    preloadRewarded();
    preloadInterstitial();
  }

  // ── 리워드 ─────────────────────────────────────────────────

  bool get isRewardedReady => _rewarded != null;

  void preloadRewarded() {
    if (_rewarded != null || _rewardedLoading) return;
    _rewardedLoading = true;

    RewardedAd.load(
      adUnitId: AdIds.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          _rewardedLoading = false;
        },
        onAdFailedToLoad: (error) {
          _rewarded = null;
          _rewardedLoading = false;
          debugPrint('리워드 광고 로드 실패: $error');
        },
      ),
    );
  }

  /// 리워드 광고를 보여준다.
  ///
  /// 반환값이 true면 보상을 지급해야 한다. 광고가 없거나 실패한 경우 false.
  /// 중요: 광고가 준비되지 않았을 때도 콘텐츠를 열어줄지는 호출부가 정한다.
  /// 여기서는 "광고를 못 봤다"만 알려준다.
  Future<bool> showRewarded() async {
    final ad = _rewarded;
    if (ad == null) {
      preloadRewarded();
      return false;
    }

    var earned = false;
    _rewarded = null; // 광고 객체는 재사용 불가

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadRewarded(); // 다음 시청을 위해 즉시 재충전
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        preloadRewarded();
        debugPrint('리워드 광고 표시 실패: $error');
      },
    );

    await ad.show(onUserEarnedReward: (_, __) => earned = true);
    return earned;
  }

  // ── 전면 ───────────────────────────────────────────────────

  void preloadInterstitial() {
    if (_interstitial != null || _interstitialLoading) return;
    _interstitialLoading = true;

    InterstitialAd.load(
      adUnitId: AdIds.interstitial,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _interstitialLoading = false;
        },
        onAdFailedToLoad: (error) {
          _interstitial = null;
          _interstitialLoading = false;
          debugPrint('전면광고 로드 실패: $error');
        },
      ),
    );
  }

  /// 화면 전환 시점에 호출. 빈도 제한과 세션 상한을 스스로 판단해
  /// 띄울 만한 때만 띄운다.
  Future<void> maybeShowInterstitial() async {
    if (_interstitialShown >= _interstitialSessionCap) return;

    _interstitialTrigger++;
    if (_interstitialTrigger % _interstitialEveryN != 0) return;

    final ad = _interstitial;
    if (ad == null) {
      preloadInterstitial();
      return;
    }

    _interstitial = null;
    _interstitialShown++;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        preloadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        preloadInterstitial();
      },
    );

    await ad.show();
  }
}
