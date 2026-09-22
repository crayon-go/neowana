import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/ad_ids.dart';
import '../core/ad_service.dart';
import '../core/theme.dart';

/// 적응형 배너 슬롯.
///
/// 고정 320x50 배너보다 적응형(anchored adaptive) 배너가 eCPM이 높다.
/// 화면 폭을 채우므로 시인성이 좋고 Google이 단가를 더 준다.
///
/// 광고가 로드되기 전에는 자리를 차지하지 않는다 — 빈 회색 박스는
/// 앱이 조악해 보이게 만들고, 로드 실패 시 영구적으로 남는다.
class BannerAdSlot extends StatefulWidget {
  const BannerAdSlot({super.key});

  @override
  State<BannerAdSlot> createState() => _BannerAdSlotState();
}

class _BannerAdSlotState extends State<BannerAdSlot> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    AdService.instance.requestsAllowed.addListener(_gateChanged);
  }

  void _gateChanged() {
    _generation++;
    _ad?.dispose();
    _ad = null;
    _loaded = false;
    _requested = false;
    if (mounted) {
      setState(() {});
      _request();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _request();
  }

  void _request() {
    if (!_requested && AdService.instance.requestsAllowed.value) {
      _requested = true;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = _generation;
    bool current() =>
        mounted &&
        generation == _generation &&
        AdService.instance.requestsAllowed.value;
    if (!current()) return;

    try {
      final width = MediaQuery.sizeOf(context).width.truncate();
      // large anchored adaptive는 기존 적응형보다 높이가 크고 eCPM도 더 높다.
      final size = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);
      if (size == null || !current()) return;

      final ad = BannerAd(
        adUnitId: AdIds.banner,
        size: size,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            if (!current() || ad != _ad) {
              ad.dispose();
              return;
            }
            setState(() => _loaded = true);
          },
          onAdFailedToLoad: (ad, error) {
            ad.dispose();
            if (current() && ad == _ad) {
              setState(() {
                _ad = null;
                _loaded = false;
              });
            }
            debugPrint('배너 로드 실패: $error');
          },
        ),
      );

      _ad = ad;
      await ad.load();
    } catch (error) {
      if (current()) {
        _ad?.dispose();
        setState(() {
          _ad = null;
          _loaded = false;
        });
      }
      debugPrint('배너 요청 실패: $error');
    }
  }

  @override
  void dispose() {
    AdService.instance.requestsAllowed.removeListener(_gateChanged);
    _generation++;
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();

    return Container(
      color: Theme.of(context).brightness == Brightness.light
          ? Theme.of(context).colorScheme.surface
          : AppTheme.ink,
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }
}
