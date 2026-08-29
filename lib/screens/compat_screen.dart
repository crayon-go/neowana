import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/day_key.dart';
import '../core/prefs.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../data/compatibility.dart';
import '../data/content/compat_text.dart';
import '../data/profile.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/share_card.dart';

/// 궁합.
///
/// 경쟁 앱의 궁합은 두 생년월일을 해싱한 난수이고, 근거를 보여주지 않는다.
/// 이 화면의 차별화는 점수가 아니라 **점수 옆에 붙은 근거 네 줄**이다.
/// 그래서 항목별 가감을 숨기지 않고 그대로 보여준다.
///
/// 리워드는 깊은 해설에만 걸고 점수·제목·근거는 무료로 준다. 점수를 가리면
/// 공유가 일어나지 않고, 공유가 이 기능의 유입 경로다.
class CompatScreen extends StatefulWidget {
  const CompatScreen({super.key, required this.profile, required this.date});

  final Profile profile;
  final DateTime date;

  @override
  State<CompatScreen> createState() => _CompatScreenState();
}

class _CompatScreenState extends State<CompatScreen> {
  final _cardKey = GlobalKey();

  CompatResult? _result;
  late bool _unlocked =
      Prefs.instance.isUnlocked(Prefs.featureCompat, widget.date);
  bool _showingAd = false;
  bool _sharing = false;

  late List<Profile> _recent = Prefs.instance.partners;

  Future<void> _run(Profile partner) async {
    await Prefs.instance.rememberPartner(partner);
    if (!mounted) return;
    setState(() {
      _recent = Prefs.instance.partners;
      _result = compatibilityOf(
        me: widget.profile,
        partner: partner,
        date: widget.date,
      );
    });
  }

  Future<void> _forget(Profile partner) async {
    await Prefs.instance.forgetPartner(partner);
    if (!mounted) return;
    setState(() => _recent = Prefs.instance.partners);
  }

  Future<void> _openInput() async {
    final partner = await showModalBottomSheet<Profile>(
      context: context,
      backgroundColor: AppTheme.inkSoft,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _PartnerSheet(),
    );
    if (partner != null) await _run(partner);
  }

  Future<void> _unlock() async {
    setState(() => _showingAd = true);
    final earned = await AdService.instance.showRewarded();

    if (!mounted) return;
    setState(() => _showingAd = false);

    if (earned) {
      await Prefs.instance.unlock(Prefs.featureCompat, widget.date);
      if (mounted) setState(() => _unlocked = true);
      return;
    }

    // 상세운세와 같은 fail-open. 광고 재고가 없을 때 막아버리면 고장난 앱으로
    // 보이고, 그 인식이 리워드 수익보다 비싸다.
    if (!AdService.instance.isRewardedReady) {
      await Prefs.instance.unlock(Prefs.featureCompat, widget.date);
      if (mounted) {
        setState(() => _unlocked = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('지금은 영상을 불러올 수 없어 그대로 열어드렸어요')),
        );
      }
    }
  }

  Future<void> _share() async {
    final r = _result;
    if (r == null || _sharing) return;

    setState(() => _sharing = true);
    final outcome = await shareBoundaryImage(
      boundaryKey: _cardKey,
      fileName: 'neowana_compat_${dayKey(r.date)}_${r.score}',
      text: '${_myLabel()} · ${_partnerLabel(r)} 궁합 ${r.score}점 — 너와 나의 운세',
    );

    if (!mounted) return;
    setState(() => _sharing = false);
    if (outcome == ShareOutcome.failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('이미지를 만들지 못했어요. 잠시 후 다시 시도해 주세요')),
      );
    }
  }

  String _myLabel() =>
      widget.profile.name.trim().isEmpty ? '나' : widget.profile.name.trim();

  String _partnerLabel(CompatResult r) =>
      r.partnerName.trim().isEmpty ? '상대' : r.partnerName.trim();

  /// 이름을 넣지 않은 사용자에게 '나님과의 궁합'이 되지 않게 한다.
  String _introTitle() {
    final name = widget.profile.name.trim();
    return name.isEmpty ? '두 사람의 궁합' : '$name님과의 궁합';
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;

    return Scaffold(
      appBar: AppBar(
        title: const Text('궁합 보기'),
        leading: const BackButton(color: AppTheme.textDim),
        actions: [
          if (r != null)
            IconButton(
              tooltip: '다른 상대',
              icon: const Icon(Icons.person_search_outlined,
                  color: AppTheme.textDim),
              onPressed: () => setState(() => _result = null),
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: r == null ? _buildPicker() : _buildResult(r),
            ),
            const BannerAdSlot(),
          ],
        ),
      ),
    );
  }

  Widget _buildPicker() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.inkSoft,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _introTitle(),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              const Text(
                '상대의 생년월일만 있으면 됩니다. 두 사람의 일간 오행과 띠 관계를 '
                '실제로 계산해서, 점수가 왜 그렇게 나왔는지까지 보여드립니다.',
                style: TextStyle(
                  color: AppTheme.textDim,
                  fontSize: 13.5,
                  height: 1.65,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_recent.isNotEmpty) ...[
          const _SectionTitle('최근 본 상대'),
          for (final p in _recent) ...[
            _RecentRow(
              partner: p,
              onTap: () => _run(p),
              onDelete: () => _forget(p),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 14),
        ],
        FilledButton.icon(
          onPressed: _openInput,
          icon: const Icon(Icons.favorite_outline_rounded, size: 20),
          label: const Text('상대 정보 입력하기'),
        ),
        const SizedBox(height: 14),
        const Text(
          '상대의 정보도 이 기기에만 저장되며 어디에도 전송되지 않습니다. '
          '최근 5명까지만 남고, 목록에서 지우면 즉시 삭제됩니다.',
          style: TextStyle(color: AppTheme.textDim, fontSize: 12, height: 1.6),
        ),
      ],
    );
  }

  Widget _buildResult(CompatResult r) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        // 캡처 대상. 화면에 보이는 그대로 공유되므로 사용자가 미리 볼 수 있다.
        RepaintBoundary(
          key: _cardKey,
          child: _ScoreCard(
            result: r,
            myLabel: _myLabel(),
            partnerLabel: _partnerLabel(r),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _sharing ? null : _share,
                icon: _sharing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.gold,
                        ),
                      )
                    : const Icon(Icons.ios_share_rounded, size: 18),
                label: Text(_sharing ? '만드는 중...' : '이미지로 공유'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.gold,
                  side: const BorderSide(color: AppTheme.inkLift),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        const _SectionTitle('이 점수의 근거'),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.inkSoft,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              for (final f in r.factors) _FactorRow(factor: f),
            ],
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          '기본 $compatBaseScore점에서 위 항목만큼 더하고 뺀 결과입니다. '
          '근거를 밝히지 않는 궁합은 숫자놀음이라고 생각합니다.',
          style: TextStyle(
            color: AppTheme.textDim,
            fontSize: 12,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 26),

        _DeepSection(
          result: r,
          unlocked: _unlocked,
          loading: _showingAd,
          onUnlock: _unlock,
        ),
        const SizedBox(height: 22),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.inkSoft,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Text(
            '• 궁합은 두 사람의 일간 오행 관계와 연지(띠) 관계, 서로의 오행 보완, '
            '그리고 보는 날의 일진으로 계산합니다.\n'
            '• 상대의 태어난 시간을 모르면 정오를 기준으로 봅니다. 시간을 넣으면 '
            '오행 분포가 조금 달라집니다.\n'
            '• 결과는 오락 목적의 창작 콘텐츠이며 어떠한 관계도 예측하거나 '
            '보장하지 않습니다.',
            style: TextStyle(
              color: AppTheme.textDim,
              fontSize: 12.5,
              height: 1.7,
            ),
          ),
        ),
      ],
    );
  }
}

/// 공유되는 카드. 캡처 영역이라 애니메이션을 두지 않는다.
///
/// [ScoreRing]을 쓰지 않는 이유: 게이지가 차오르는 도중에 공유 버튼을 누르면
/// 절반만 채워진 이미지가 나간다.
class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.result,
    required this.myLabel,
    required this.partnerLabel,
  });

  final CompatResult result;
  final String myLabel;
  final String partnerLabel;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final color = AppTheme.tierColor(r.score);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF2E2A5C), Color(0xFF3E3468)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        children: [
          Text(
            '${r.date.year}년 ${r.date.month}월 ${r.date.day}일',
            style: const TextStyle(color: AppTheme.textDim, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: _Name(myLabel, sub: r.mine.animal)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Text('♡', style: TextStyle(color: AppTheme.gold, fontSize: 18)),
              ),
              Flexible(child: _Name(partnerLabel, sub: r.theirs.animal)),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${r.score}',
                style: TextStyle(
                  color: color,
                  fontSize: 56,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -2.5,
                ),
              ),
              const Text(
                '점',
                style: TextStyle(
                  color: AppTheme.textDim,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            compatTierLabel(r.tier),
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            r.headline,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 16.5,
              fontWeight: FontWeight.w600,
              height: 1.5,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 14),
          // 근거를 이미지에도 남긴다. "왜 이 점수인지 보여주는 앱"이라는 인상이
          // 대화방에서 그대로 전달되는 편이 낫다.
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              _Tag(ohaengBondLabel[r.ohaengBond]!),
              _Tag(zhiBondLabel[r.zhiBond]!),
              if (r.complementCount > 0) _Tag('오행 보완 ${r.complementCount}'),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: AppTheme.text.withValues(alpha: 0.08), height: 1),
          const SizedBox(height: 12),
          const ShareWatermark(),
        ],
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name(this.name, {required this.sub});
  final String name;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppTheme.text,
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '$sub띠',
          style: const TextStyle(color: AppTheme.textDim, fontSize: 11.5),
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.ink.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(color: AppTheme.goldSoft, fontSize: 11.5),
      ),
    );
  }
}

class _FactorRow extends StatelessWidget {
  const _FactorRow({required this.factor});
  final CompatFactor factor;

  @override
  Widget build(BuildContext context) {
    final d = factor.delta;
    // 0점 항목까지 초록/보라로 칠하면 의미가 없는 색이 된다.
    final color = d > 0
        ? AppTheme.tierGood
        : d < 0
            ? AppTheme.tierCaution
            : AppTheme.textDim;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  factor.label,
                  style: const TextStyle(
                    color: AppTheme.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  factor.text,
                  style: const TextStyle(
                    color: AppTheme.textDim,
                    fontSize: 12.5,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            d > 0 ? '+$d' : '$d',
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// 리워드로 여는 해설. 화면 전체를 덮지 않고 이 카드만 가린다.
///
/// 상세운세처럼 전면 오버레이를 쓰면 점수 카드까지 가려져 공유를 못 하게 된다.
class _DeepSection extends StatelessWidget {
  const _DeepSection({
    required this.result,
    required this.unlocked,
    required this.loading,
    required this.onUnlock,
  });

  final CompatResult result;
  final bool unlocked;
  final bool loading;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '두 사람 이야기',
            style: TextStyle(
              color: AppTheme.goldSoft,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            result.freeLine,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 14.5,
              height: 1.7,
            ),
          ),
          for (final line in result.deepLines) ...[
            const SizedBox(height: 14),
            Text(
              line,
              style: const TextStyle(
                color: AppTheme.textDim,
                fontSize: 14,
                height: 1.75,
              ),
            ),
          ],
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.inkLift,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              result.advice,
              style: const TextStyle(
                color: AppTheme.goldSoft,
                fontSize: 13.5,
                height: 1.65,
              ),
            ),
          ),
        ],
      ),
    );

    if (unlocked) return body;

    return Stack(
      children: [
        body,
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
              child: Container(
                color: AppTheme.ink.withValues(alpha: 0.66),
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock_outline_rounded,
                        color: AppTheme.gold, size: 24),
                    const SizedBox(height: 14),
                    const Text(
                      '두 사람 이야기가 준비되었어요',
                      style: TextStyle(
                        color: AppTheme.text,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '오행 관계 해설 · 띠 관계 해설 · 조언\n'
                      '짧은 영상 하나로 오늘 하루 내내 열려 있습니다.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.textDim,
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: loading ? null : onUnlock,
                        icon: loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.ink,
                                ),
                              )
                            : const Icon(Icons.play_circle_fill_rounded,
                                size: 20),
                        label: Text(loading ? '불러오는 중...' : '영상 보고 해설 열기'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({
    required this.partner,
    required this.onTap,
    required this.onDelete,
  });

  final Profile partner;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final b = partner.birth;
    final name = partner.name.trim().isEmpty ? '이름 없음' : partner.name.trim();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
        decoration: BoxDecoration(
          color: AppTheme.inkSoft,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: AppTheme.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${partner.lunar ? '음력' : '양력'} '
                    '${b.year}년 ${b.month}월 ${b.day}일'
                    '${partner.birthHour == null ? '' : ' · ${partner.sajuHour!.label}'}',
                    style: const TextStyle(
                      color: AppTheme.textDim,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '목록에서 지우기',
              icon: const Icon(Icons.close_rounded,
                  size: 18, color: AppTheme.textDim),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

/// 상대 정보 입력 시트. 온보딩과 같은 항목을 쓰지만 성별은 묻지 않는다
/// (궁합 계산에 쓰이지 않는데 남의 정보를 더 받을 이유가 없다).
class _PartnerSheet extends StatefulWidget {
  const _PartnerSheet();

  @override
  State<_PartnerSheet> createState() => _PartnerSheetState();
}

class _PartnerSheetState extends State<_PartnerSheet> {
  final _name = TextEditingController();
  DateTime _birth = DateTime(1995, 1, 1);
  bool _lunar = false;
  int? _birthHour;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickBirth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth,
      firstDate: DateTime(1930),
      lastDate: DateTime.now(),
      helpText: '상대의 생년월일',
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) setState(() => _birth = picked);
  }

  Future<void> _pickHour() async {
    final picked = await showModalBottomSheet<int?>(
      context: context,
      backgroundColor: AppTheme.inkSoft,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _HourSheet(),
    );
    if (picked != null) {
      setState(() => _birthHour = picked == -1 ? null : picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final h = _birthHour;

    return SafeArea(
      child: Padding(
        // 키보드가 올라와도 입력칸이 가려지지 않게 한다.
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '상대 정보',
                style: TextStyle(
                  color: AppTheme.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),

              const _FieldLabel('생년월일', required: true),
              const SizedBox(height: 8),
              _Tappable(
                onTap: _pickBirth,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_birth.year}년 ${_birth.month}월 ${_birth.day}일',
                        style: t.titleMedium,
                      ),
                    ),
                    const Icon(Icons.calendar_today_outlined,
                        size: 18, color: AppTheme.textDim),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _SmallChip(
                    label: '양력',
                    selected: !_lunar,
                    onTap: () => setState(() => _lunar = false),
                  ),
                  const SizedBox(width: 8),
                  _SmallChip(
                    label: '음력',
                    selected: _lunar,
                    onTap: () => setState(() => _lunar = true),
                  ),
                ],
              ),

              const SizedBox(height: 20),
              const _FieldLabel('이름 또는 별칭'),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                maxLength: 12,
                textInputAction: TextInputAction.done,
                style: t.titleMedium,
                decoration: InputDecoration(
                  hintText: '비워두어도 괜찮아요',
                  hintStyle:
                      const TextStyle(color: AppTheme.textDim, fontSize: 15),
                  counterText: '',
                  filled: true,
                  fillColor: AppTheme.inkLift,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18, vertical: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 14),
              const _FieldLabel('태어난 시간'),
              const SizedBox(height: 8),
              _Tappable(
                onTap: _pickHour,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        h == null
                            ? '모름'
                            : '${SajuHour.of(h).label} · ${SajuHour.of(h).range}',
                        style: h == null
                            ? const TextStyle(
                                color: AppTheme.textDim, fontSize: 15)
                            : t.titleMedium,
                      ),
                    ),
                    const Icon(Icons.expand_more,
                        size: 20, color: AppTheme.textDim),
                  ],
                ),
              ),

              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  Profile(
                    name: _name.text.trim(),
                    birth: _birth,
                    // 궁합에 성별을 쓰지 않으므로 묻지 않는다.
                    gender: Gender.unspecified,
                    birthHour: _birthHour,
                    lunar: _lunar,
                  ),
                ),
                child: const Text('궁합 보기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HourSheet extends StatelessWidget {
  const _HourSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(
                '상대가 태어난 시간',
                style: TextStyle(
                  color: AppTheme.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    title: const Text('모름',
                        style: TextStyle(color: AppTheme.text, fontSize: 15)),
                    subtitle: const Text('시간을 빼고 봅니다',
                        style:
                            TextStyle(color: AppTheme.textDim, fontSize: 12.5)),
                    onTap: () => Navigator.pop(context, -1),
                  ),
                  for (final saju in SajuHour.values)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      title: Text(saju.label,
                          style: const TextStyle(
                              color: AppTheme.text, fontSize: 15)),
                      subtitle: Text(saju.range,
                          style: const TextStyle(
                              color: AppTheme.textDim, fontSize: 12.5)),
                      onTap: () => Navigator.pop(context, saju.startHour),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          color: AppTheme.text,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text, {this.required = false});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          text,
          style: const TextStyle(
            color: AppTheme.text,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (required)
          const Text(' *', style: TextStyle(color: AppTheme.gold, fontSize: 13.5))
        else
          const Text('  선택',
              style: TextStyle(color: AppTheme.textDim, fontSize: 11.5)),
      ],
    );
  }
}

class _Tappable extends StatelessWidget {
  const _Tappable({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: AppTheme.inkLift,
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      ),
    );
  }
}

class _SmallChip extends StatelessWidget {
  const _SmallChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.gold : AppTheme.inkLift,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppTheme.ink : AppTheme.textDim,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// 궁합에서는 '대길/길/평/주의'가 어색하다. 관계에 맞는 말로 바꿔 쓴다.
String compatTierLabel(FortuneTier tier) => switch (tier) {
      FortuneTier.great => '아주 좋음',
      FortuneTier.good => '좋음',
      FortuneTier.fair => '보통',
      FortuneTier.caution => '조심',
    };
