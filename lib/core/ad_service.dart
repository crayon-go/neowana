import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_ids.dart';
import 'consent.dart';

/// 광고 로딩·노출을 한 곳에서 관리한다.
///
/// 설계 원칙:
/// 1. 리워드 광고가 주 수익원이다 (eCPM이 배너의 5~10배). 사용자가 스스로
///    보겠다고 선택하는 광고이므로 리텐션도 해치지 않는다.
/// 2. 전면광고는 세션당 상한을 둔다. 탭 전환마다 띄우면 단기 수익은 오르지만
///    리텐션이 무너져 총수익은 오히려 감소한다.
/// 3. 앱 첫 실행 직후에는 절대 전면광고를 띄우지 않는다 (AdMob 정책 위반).
class AdService {
  AdService._() {
    ConsentManager.canRequestAds.addListener(_consentChanged);
  }
  static final instance = AdService._();

  bool _initialized = false;
  bool _sdkInitialized = false;
  Future<void>? _initializing;
  final _requestsAllowed = ValueNotifier(false);
  ValueListenable<bool> get requestsAllowed => _requestsAllowed;
  bool get _allowed =>
      _requestsAllowed.value && ConsentManager.canRequestAds.value;
  int _generation = 0;
  RewardedAd? _showingRewarded;
  InterstitialAd? _showingInterstitial;
  Completer<bool>? _rewardResult;

  void _consentChanged() {
    if (ConsentManager.canRequestAds.value) {
      unawaited(init());
      return;
    }
    _generation++;
    _requestsAllowed.value = false;
    _rewarded?.dispose();
    _interstitial?.dispose();
    _showingRewarded?.dispose();
    _showingInterstitial?.dispose();
    _rewarded = null;
    _interstitial = null;
    _showingRewarded = null;
    _showingInterstitial = null;
    _rewardedLoading = false;
    _interstitialLoading = false;
    if (_rewardResult != null && !_rewardResult!.isCompleted) {
      _rewardResult!.complete(false);
    }
    _rewardResult = null;
  }

  bool _current(int generation) => _allowed && generation == _generation;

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

  Future<void> init() {
    if (!ConsentManager.canRequestAds.value) return Future.value();
    if (_initializing != null) return _initializing!;
    final completed = Completer<void>();
    _initializing = completed.future;
    _initialize().then((_) => completed.complete());
    return completed.future;
  }

  Future<void> _initialize() async {
    final generation = _generation;
    try {
      if (!_sdkInitialized) {
        await MobileAds.instance.initialize();
        _sdkInitialized = true;
      }
      if (!ConsentManager.canRequestAds.value || generation != _generation) {
        return;
      }

      // 아동 대상 앱이 아님을 명시.
      // child로 잘못 설정하면 맞춤 광고가 차단되어 단가가 크게 떨어진다.
      // 반대로 실제 아동 대상 앱인데 unspecified로 두면 COPPA 위반이 된다.
      // 운세 앱은 성인 대상이므로 unspecified가 맞다.
      if (!_initialized) {
        await MobileAds.instance.updateRequestConfiguration(
          RequestConfiguration(
            ageRestrictedTreatment: AgeRestrictedTreatment.unspecified,
            maxAdContentRating: MaxAdContentRating.pg,
            // 내 기기에서는 실 광고 단위여도 테스트 광고만 받는다.
            // 자세한 등록 방법은 AdIds.testDeviceIds 주석 참고.
            testDeviceIds: AdIds.testDeviceIds,
          ),
        );
      }

      if (!ConsentManager.canRequestAds.value || generation != _generation) {
        return;
      }
      _initialized = true;
      _requestsAllowed.value = true;

      // 미리 받아둔다. 사용자가 버튼을 누른 뒤 로딩을 시작하면 체감 대기가 길어
      // 이탈한다 = 수익 손실.
      preloadRewarded();
      preloadInterstitial();
    } catch (error) {
      debugPrint('광고 초기화 실패: $error');
    } finally {
      _initializing = null;
      if (generation != _generation && ConsentManager.canRequestAds.value) {
        unawaited(init());
      }
    }
  }

  // ── 리워드 ─────────────────────────────────────────────────

  bool get isRewardedReady => _allowed && _rewarded != null;

  Future<void> preloadRewarded() async {
    if (!_allowed ||
        _rewarded != null ||
        _rewardedLoading ||
        _showingRewarded != null) {
      return;
    }
    final generation = _generation;
    _rewardedLoading = true;
    try {
      await RewardedAd.load(
        adUnitId: AdIds.rewarded,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_current(generation)) {
              ad.dispose();
              return;
            }
            _rewarded = ad;
            _rewardedLoading = false;
          },
          onAdFailedToLoad: (error) {
            if (!_current(generation)) return;
            _rewarded = null;
            _rewardedLoading = false;
            debugPrint('리워드 광고 로드 실패: $error');
          },
        ),
      );
    } catch (error) {
      if (_current(generation)) _rewardedLoading = false;
      debugPrint('리워드 광고 요청 실패: $error');
    }
  }

  /// 리워드 광고를 보여준다.
  ///
  /// 반환값이 true면 보상을 지급해야 한다. 광고가 없거나 실패한 경우 false.
  /// 표시 명령 응답이 아닌 닫힘 이벤트까지 기다리고, 동의 철회 시 false로 끝낸다.
  /// 중요: 광고가 준비되지 않았을 때도 콘텐츠를 열어줄지는 호출부가 정한다.
  /// 여기서는 "광고를 못 봤다"만 알려준다.
  Future<bool> showRewarded() async {
    if (!_allowed || _showingRewarded != null) return false;
    final ad = _rewarded;
    if (ad == null) {
      preloadRewarded();
      return false;
    }

    var earned = false;
    final generation = _generation;
    final result = Completer<bool>();
    _rewardResult = result;
    _showingRewarded = ad;
    _rewarded = null; // 광고 객체는 재사용 불가

    void finish(bool rewarded) {
      ad.dispose();
      if (!result.isCompleted) {
        result.complete(_current(generation) && rewarded);
      }
      if (!_current(generation) || _showingRewarded != ad) return;
      _showingRewarded = null;
      _rewardResult = null;
      preloadRewarded();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        finish(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        finish(false);
        debugPrint('리워드 광고 표시 실패: $error');
      },
    );

    try {
      unawaited(ad.show(onUserEarnedReward: (_, __) {
        if (_current(generation) && !result.isCompleted) earned = true;
      }).catchError((Object error) {
        finish(false);
        debugPrint('리워드 광고 표시 요청 실패: $error');
      }));
    } catch (error) {
      finish(false);
      debugPrint('리워드 광고 표시 요청 실패: $error');
    }
    return result.future;
  }

  // ── 전면 ───────────────────────────────────────────────────

  Future<void> preloadInterstitial() async {
    if (!_allowed ||
        _interstitial != null ||
        _interstitialLoading ||
        _showingInterstitial != null) {
      return;
    }
    final generation = _generation;
    _interstitialLoading = true;
    try {
      await InterstitialAd.load(
        adUnitId: AdIds.interstitial,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            if (!_current(generation)) {
              ad.dispose();
              return;
            }
            _interstitial = ad;
            _interstitialLoading = false;
          },
          onAdFailedToLoad: (error) {
            if (!_current(generation)) return;
            _interstitial = null;
            _interstitialLoading = false;
            debugPrint('전면광고 로드 실패: $error');
          },
        ),
      );
    } catch (error) {
      if (_current(generation)) _interstitialLoading = false;
      debugPrint('전면광고 요청 실패: $error');
    }
  }

  /// 화면 전환 시점에 호출. 빈도 제한과 세션 상한을 스스로 판단해
  /// 띄울 만한 때만 띄운다.
  Future<void> maybeShowInterstitial() async {
    if (!_allowed || _showingInterstitial != null) return;
    if (_interstitialShown >= _interstitialSessionCap) return;

    _interstitialTrigger++;
    if (_interstitialTrigger % _interstitialEveryN != 0) return;

    final ad = _interstitial;
    if (ad == null) {
      preloadInterstitial();
      return;
    }

    _interstitial = null;
    _showingInterstitial = ad;
    final generation = _generation;
    _interstitialShown++;

    void finish() {
      ad.dispose();
      if (!_current(generation) || _showingInterstitial != ad) return;
      _showingInterstitial = null;
      preloadInterstitial();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        finish();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        finish();
      },
    );

    try {
      await ad.show();
    } catch (error) {
      finish();
      debugPrint('전면광고 표시 요청 실패: $error');
    }
  }
}
