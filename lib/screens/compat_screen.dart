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
import '../widgets/reward_gate.dart';
import '../widgets/share_card.dart';
import '../widgets/ui.dart';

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
      isScrollControlled: true,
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
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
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
        actions: [
          if (r != null)
            IconButton(
              tooltip: '다른 상대',
              icon: const Icon(Icons.person_search_outlined),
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
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: Sp.pageInsets,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_introTitle(), style: t.titleMedium),
              const SizedBox(height: Sp.md),
              Text(
                '상대의 생년월일만 있으면 됩니다. 두 사람의 일간 오행과 띠 관계를 '
                '실제로 계산해서, 점수가 왜 그렇게 나왔는지까지 보여드립니다.',
                style: t.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.section),
        if (_recent.isNotEmpty) ...[
          const SectionHeader('최근 본 상대'),
          for (final p in _recent) ...[
            _RecentRow(
              partner: p,
              onTap: () => _run(p),
              onDelete: () => _forget(p),
            ),
            if (p != _recent.last) const SizedBox(height: Sp.sm),
          ],
          const SizedBox(height: Sp.xxl),
        ],
        FilledButton.icon(
          onPressed: _openInput,
          icon: const Icon(Icons.favorite_outline_rounded, size: 20),
          label: const Text('상대 정보 입력하기'),
        ),
        const SizedBox(height: Sp.lg),
        const Footnote(
          '상대의 정보도 이 기기에만 저장되며 어디에도 전송되지 않습니다. '
          '최근 5명까지만 남고, 목록에서 지우면 즉시 삭제됩니다.',
          center: true,
        ),
      ],
    );
  }

  Widget _buildResult(CompatResult r) {
    return ListView(
      padding: Sp.pageInsets,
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
        const SizedBox(height: Sp.md),
        OutlinedButton.icon(
          onPressed: _sharing ? null : _share,
          icon: _sharing
              ? const ButtonSpinner(color: AppTheme.gold)
              : const Icon(Icons.ios_share_rounded, size: 20, color: AppTheme.gold),
          label: Text(
            _sharing ? '만드는 중…' : '이미지로 공유',
            style: const TextStyle(color: AppTheme.gold),
          ),
        ),
        const SizedBox(height: Sp.section),

        const SectionHeader('이 점수의 근거'),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.xs),
          child: Column(
            children: [
              for (final f in r.factors) ...[
                _FactorRow(factor: f),
                if (f != r.factors.last) const Divider(),
              ],
            ],
          ),
        ),
        const SizedBox(height: Sp.md),
        const Footnote(
          '기본 $compatBaseScore점에서 위 항목만큼 더하고 뺀 결과입니다. '
          '근거를 밝히지 않는 궁합은 숫자놀음이라고 생각합니다.',
        ),
        const SizedBox(height: Sp.section),

        const SectionHeader('두 사람 이야기'),
        _DeepSection(
          result: r,
          unlocked: _unlocked,
          loading: _showingAd,
          onUnlock: _unlock,
        ),
        const SizedBox(height: Sp.section),

        const AppCard(
          child: Footnote(
            '• 궁합은 두 사람의 일간 오행 관계와 연지(띠) 관계, 서로의 오행 보완, '
            '그리고 보는 날의 일진으로 계산합니다.\n'
            '• 상대의 태어난 시간을 모르면 정오를 기준으로 봅니다. 시간을 넣으면 '
            '오행 분포가 조금 달라집니다.\n'
            '• 결과는 오락 목적의 창작 콘텐츠이며 어떠한 관계도 예측하거나 '
            '보장하지 않습니다.',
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
    final t = Theme.of(context).textTheme;
    final r = result;
    final color = AppTheme.tierColor(r.score);

    return AppCard(
      gradient: true,
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.xxl, Sp.xxl, Sp.xl),
      child: Column(
        children: [
          Text(
            '${r.date.year}년 ${r.date.month}월 ${r.date.day}일',
            style: t.labelMedium,
          ),
          const SizedBox(height: Sp.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: _Name(myLabel, sub: r.mine.animal)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Sp.lg),
                child: Text('♡', style: TextStyle(color: AppTheme.gold, fontSize: 20)),
              ),
              Flexible(child: _Name(partnerLabel, sub: r.theirs.animal)),
            ],
          ),
          const SizedBox(height: Sp.xl),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${r.score}',
                style: TextStyle(
                  color: color,
                  fontSize: 60,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -2.5,
                ),
              ),
              const SizedBox(width: 2),
              Text('점', style: t.titleSmall?.copyWith(color: AppTheme.textDim)),
            ],
          ),
          const SizedBox(height: Sp.sm),
          Text(
            compatTierLabel(r.tier),
            style: t.labelMedium?.copyWith(color: color, letterSpacing: 1.4),
          ),
          const SizedBox(height: Sp.lg),
          Text(
            r.headline,
            textAlign: TextAlign.center,
            style: t.titleSmall?.copyWith(fontSize: 17, height: 1.5),
          ),
          const SizedBox(height: Sp.lg),
          // 근거를 이미지에도 남긴다. "왜 이 점수인지 보여주는 앱"이라는 인상이
          // 대화방에서 그대로 전달되는 편이 낫다.
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              Pill(ohaengBondLabel[r.ohaengBond]!, color: AppTheme.goldSoft),
              Pill(zhiBondLabel[r.zhiBond]!, color: AppTheme.goldSoft),
              if (r.complementCount > 0)
                Pill('오행 보완 ${r.complementCount}', color: AppTheme.goldSoft),
            ],
          ),
          const SizedBox(height: Sp.xl),
          Divider(color: AppTheme.text.withValues(alpha: 0.08)),
          const SizedBox(height: Sp.md),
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
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: t.titleSmall,
        ),
        const SizedBox(height: Sp.xs),
        Text('$sub띠', style: t.labelMedium),
      ],
    );
  }
}

class _FactorRow extends StatelessWidget {
  const _FactorRow({required this.factor});
  final CompatFactor factor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final d = factor.delta;
    // 0점 항목까지 초록/보라로 칠하면 의미가 없는 색이 된다.
    final color = d > 0
        ? AppTheme.tierGood
        : d < 0
            ? AppTheme.tierCaution
            : AppTheme.textDim;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(factor.label, style: t.titleSmall),
                const SizedBox(height: Sp.xs),
                Text(factor.text, style: t.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: Sp.lg),
          Text(
            d > 0 ? '+$d' : '$d',
            style: t.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700),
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
    final t = Theme.of(context).textTheme;
    final body = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(result.freeLine, style: t.bodyLarge),
          for (final line in result.deepLines) ...[
            const SizedBox(height: Sp.lg),
            Text(line, style: t.bodyMedium),
          ],
          const SizedBox(height: Sp.xl),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Sp.lg),
            decoration: BoxDecoration(
              color: AppTheme.inkLift,
              borderRadius: BorderRadius.circular(Rad.inner),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('두 사람에게'),
                const SizedBox(height: Sp.sm),
                Text(result.advice, style: t.bodyLarge?.copyWith(color: AppTheme.goldSoft)),
              ],
            ),
          ),
        ],
      ),
    );

    return RewardOverlay(
      unlocked: unlocked,
      radius: Rad.card,
      dense: true,
      title: '두 사람 이야기가 준비됐어요',
      benefits: const ['오행 관계 해설', '띠 관계 해설', '두 사람에게 조언'],
      loading: loading,
      onUnlock: onUnlock,
      child: body,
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

    return EntryTile(
      title: name,
      subtitle: '${partner.lunar ? '음력' : '양력'} '
          '${b.year}년 ${b.month}월 ${b.day}일'
          '${partner.birthHour == null ? '' : ' · ${partner.sajuHour!.label}'}',
      onTap: onTap,
      trailing: IconButton(
        tooltip: '목록에서 지우기',
        icon: const Icon(Icons.close_rounded, size: 20, color: AppTheme.textDim),
        onPressed: onDelete,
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
      isScrollControlled: true,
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
          padding: sheetInsets,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('상대 정보', style: t.titleMedium),
              const SizedBox(height: Sp.xxl),

              const FieldLabel('생년월일', required: true),
              TappableField(
                text: '${_birth.year}년 ${_birth.month}월 ${_birth.day}일',
                icon: Icons.calendar_today_outlined,
                fill: AppTheme.inkLift,
                onTap: _pickBirth,
              ),
              const SizedBox(height: Sp.sm),
              Row(
                children: [
                  SegmentChip(
                    label: '양력',
                    selected: !_lunar,
                    onTap: () => setState(() => _lunar = false),
                  ),
                  const SizedBox(width: Sp.sm),
                  SegmentChip(
                    label: '음력',
                    selected: _lunar,
                    onTap: () => setState(() => _lunar = true),
                  ),
                ],
              ),

              const SizedBox(height: Sp.xxl),
              const FieldLabel('이름 또는 별칭'),
              TextField(
                controller: _name,
                maxLength: 12,
                textInputAction: TextInputAction.done,
                style: t.titleSmall,
                decoration: const InputDecoration(
                  hintText: '비워두어도 괜찮아요',
                  counterText: '',
                  fillColor: AppTheme.inkLift,
                ),
              ),

              const SizedBox(height: Sp.xxl),
              const FieldLabel('태어난 시간'),
              TappableField(
                text: h == null
                    ? '모름'
                    : '${SajuHour.of(h).label} · ${SajuHour.of(h).range}',
                placeholder: h == null,
                fill: AppTheme.inkLift,
                onTap: _pickHour,
              ),

              const SizedBox(height: Sp.section),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.page, Sp.sm, Sp.page, Sp.sm),
              child: Text('상대가 태어난 시간',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: Sp.md),
                children: [
                  ListTile(
                    title: const Text('모름'),
                    subtitle: const Text('시간을 빼고 봅니다'),
                    onTap: () => Navigator.pop(context, -1),
                  ),
                  for (final saju in SajuHour.values)
                    ListTile(
                      title: Text(saju.label),
                      subtitle: Text(saju.range),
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

/// 궁합에서는 '대길/길/평/주의'가 어색하다. 관계에 맞는 말로 바꿔 쓴다.
String compatTierLabel(FortuneTier tier) => switch (tier) {
      FortuneTier.great => '아주 좋음',
      FortuneTier.good => '좋음',
      FortuneTier.fair => '보통',
      FortuneTier.caution => '조심',
    };
