import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/day_key.dart';
import '../core/firebase_boot.dart';
import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../data/compatibility.dart';
import '../data/content/compat_text.dart';
import '../data/content/mascot_lines.dart';
import '../data/profile.dart';
import '../data/score_reason.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/birth_input.dart';
import '../widgets/mascot.dart';
import '../widgets/reward_gate.dart';
import '../widgets/share_card.dart';
import '../widgets/score_limits.dart';
import '../widgets/ui.dart';
import 'challenge_screen.dart';
import 'group_compat_screen.dart';

/// 받은 사람이 이미지만 보고 끝나지 않도록 설치 링크를 붙인다.
String compatShareText(String me, String partner, int score) => tr(
      '{me} · {partner} 궁합 {score}점 — 너와 나의 운세\n'
      '우리 궁합도 보러 가기 {link}',
      {
        'me': me,
        'partner': partner,
        'score': score,
        'link': InstallInvite.storeLink(source: 'compat_share'),
      },
    );

/// 궁합.
///
/// 경쟁 앱의 궁합은 두 생년월일을 해싱한 난수이고, 근거를 보여주지 않는다.
/// 이 화면의 차별화는 점수가 아니라 **점수 옆에 붙은 근거 네 줄**이다.
/// 그래서 가장 크게 움직인 항목을 한 줄로 먼저 말하고, 펼치면 항목별 가감을
/// 전부 보여준다(광고 없이).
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
  final _shareButtonKey = GlobalKey();

  CompatResult? _result;
  late bool _unlocked =
      Prefs.instance.isUnlocked(Prefs.featureCompat, widget.date);
  bool _showingAd = false;
  bool _sharing = false;

  late List<Profile> _recent = Prefs.instance.partners;

  Future<void> _run(Profile partner) async {
    final error = partner.validationError ?? widget.profile.validationError;
    if (error != null) throw FormatException(error);
    final result = compatibilityOf(
      me: widget.profile,
      partner: partner,
      date: widget.date,
    );
    await Prefs.instance.rememberPartner(partner);
    if (!mounted) return;
    Analytics.log('compat_view');
    setState(() {
      _recent = Prefs.instance.partners;
      _result = result;
    });
  }

  Future<void> _forget(Profile partner) async {
    await Prefs.instance.forgetPartner(partner);
    if (!mounted) return;
    setState(() => _recent = Prefs.instance.partners);
  }

  Future<void> _openInput({Profile? initial}) async {
    await showModalBottomSheet<Profile>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PartnerSheet(initial: initial, onSave: _run),
    );
  }

  Future<void> _selectRecent(Profile partner) async {
    if (!partner.isValid || partner.birthTimeNeedsReview) {
      await _openInput(initial: partner);
      return;
    }
    try {
      await _run(partner);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('궁합을 저장하지 못했어요. 다시 시도해 주세요.'))),
      );
    }
  }

  Future<void> _unlock() async {
    if (_showingAd || _unlocked) return;
    setState(() => _showingAd = true);
    // 시작 전 재고 없음만 fail-open. 광고 취소·동의 철회와 구분한다.
    final hadReadyAd = AdService.instance.isRewardedReady;
    try {
      final earned = await AdService.instance.showRewarded();
      if (!mounted || (hadReadyAd && !earned)) return;
      await Prefs.instance.unlock(Prefs.featureCompat, widget.date);
      if (!mounted) return;
      setState(() => _unlocked = true);
      if (!earned) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('해설 열기 상태를 저장하지 못했어요. 다시 시도해 주세요.'))));
      }
    } finally {
      if (mounted) setState(() => _showingAd = false);
    }
  }

  Future<void> _share() async {
    final r = _result;
    if (r == null || _sharing) return;

    final prefs = Prefs.instance;
    final uid = prefs.activeUid;
    bool isCurrent() {
      try {
        return mounted &&
            identical(prefs, Prefs.instance) &&
            prefs.activeUid == uid &&
            identical(_result, r) &&
            (!FirebaseBoot.ready || AuthService.instance.user?.uid == uid);
      } catch (_) {
        return false;
      }
    }

    if (!isCurrent()) return;
    final box = _shareButtonKey.currentContext?.findRenderObject();
    final origin = box is RenderBox && box.attached && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _sharing = true);
    final outcome = await shareBoundaryImage(
      boundaryKey: _cardKey,
      fileName: 'neowana_compat_${dayKey(r.date)}_${r.score}',
      text: compatShareText(_myLabel(), _partnerLabel(r), r.score),
      sharePositionOrigin: origin,
      isCurrent: isCurrent,
    );

    final current = isCurrent();
    if (!mounted) return;
    setState(() => _sharing = false);
    if (outcome == ShareOutcome.shared) Analytics.share('compat');
    if (!current) return;
    if (outcome == ShareOutcome.failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('이미지를 만들거나 공유하지 못했어요. 잠시 후 다시 시도해 주세요.'))),
      );
    } else if (outcome == ShareOutcome.unconfirmed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('공유 결과를 확인할 수 없어요. 선택한 앱에서 확인해 주세요.'))),
      );
    }
  }

  String _myLabel() =>
      widget.profile.name.trim().isEmpty ? tr('나') : widget.profile.name.trim();

  String _partnerLabel(CompatResult r) =>
      r.partnerName.trim().isEmpty ? tr('상대') : r.partnerName.trim();

  /// 이름을 넣지 않은 사용자에게 '나님과의 궁합'이 되지 않게 한다.
  String _introTitle() {
    final name = widget.profile.name.trim();
    return name.isEmpty
        ? tr('두 사람의 궁합')
        : tr('{name}님과의 궁합', {'name': name});
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('궁합 보기')),
        actions: [
          if (r != null)
            IconButton(
              tooltip: tr('다른 상대'),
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
                tr('상대의 생년월일만 있으면 됩니다. 두 사람의 일간 오행과 띠 관계를 '
                    '실제로 계산해서, 점수가 왜 그렇게 나왔는지까지 보여드립니다.'),
                style: t.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.section),
        ValueListenableBuilder(
          valueListenable: InstallInvite.instance.challenge,
          builder: (context, challenge, _) => challenge == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: Sp.xxl),
                  child: EntryTile(
                    leading: const EmojiBadge('💌'),
                    title: tr('{sender}이 보낸 도전장',
                        {'sender': challenge.senderCall}),
                    subtitle: tr('오늘 두 사람의 궁합 다시 보기'),
                    accent: true,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChallengeScreen(
                          profile: widget.profile,
                          challenge: challenge,
                          date: widget.date,
                          canConnect: false,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        if (_recent.isNotEmpty) ...[
          SectionHeader(tr('최근 본 상대')),
          for (final p in _recent) ...[
            _RecentRow(
              partner: p,
              onTap: () => _selectRecent(p),
              onDelete: () => _forget(p),
            ),
            if (p != _recent.last) const SizedBox(height: Sp.sm),
          ],
          const SizedBox(height: Sp.xxl),
        ],
        FilledButton.icon(
          onPressed: _openInput,
          icon: const Icon(Icons.favorite_outline_rounded, size: 20),
          label: Text(tr('상대 정보 입력하기')),
        ),
        const SizedBox(height: Sp.sm),
        OutlinedButton.icon(
          onPressed: () => sendChallenge(context, widget.profile),
          icon: const Icon(Icons.send_rounded, size: 20, color: AppTheme.gold),
          label: Text(tr('생일을 모르면 도전장 보내기'),
              style: const TextStyle(color: AppTheme.gold)),
        ),
        const SizedBox(height: Sp.lg),
        Footnote(
          tr('궁합 상대는 계정별 기기 목록에 최근 5명까지 저장해요. '
              '인연에서 가져오기를 선택하면 서버에 비공개 지인으로 등록되며, '
              '두 목록의 삭제는 별개예요. 기기 백업은 운영체제 설정을 따릅니다.'),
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
          child: CompatScoreCard.of(
            r,
            myLabel: _myLabel(),
            partnerLabel: _partnerLabel(r),
          ),
        ),
        const SizedBox(height: Sp.md),
        OutlinedButton.icon(
          key: _shareButtonKey,
          onPressed: _sharing ? null : _share,
          icon: _sharing
              ? const ButtonSpinner(color: AppTheme.gold)
              : const Icon(Icons.ios_share_rounded,
                  size: 20, color: AppTheme.gold),
          label: Text(
            _sharing ? tr('만드는 중…') : tr('이미지로 공유'),
            style: const TextStyle(color: AppTheme.gold),
          ),
        ),
        const SizedBox(height: Sp.section),

        SectionHeader(tr('이 점수인 이유')),
        CompatReasonCard(result: r),
        const SizedBox(height: Sp.md),
        MascotSays(
          pose: _yeoniPose[r.tier]!,
          text: compatYeoniLines[r.tier]!,
          height: 96,
          // 아주 좋은 궁합이면 연이가 한 번 폴짝 뛰며 축하한다.
          motion: r.tier == FortuneTier.great
              ? MascotMotion.yeoniCelebrate
              : null,
        ),
        const SizedBox(height: Sp.section),

        SectionHeader(tr('두 사람 이야기')),
        _DeepSection(
          result: r,
          unlocked: _unlocked,
          loading: _showingAd,
          onUnlock: _unlock,
        ),
        const SizedBox(height: Sp.section),

        SectionHeader(tr('다음엔 어디로')),
        EntryTile(
          leading: const MascotImage(MascotPose.yeoniSendoff, height: 44),
          title: tr('도전장 보내기'),
          subtitle: tr('생일을 몰라도 궁합을 볼 수 있어요'),
          onTap: () => sendChallenge(context, widget.profile),
        ),
        const SizedBox(height: Sp.sm),
        EntryTile(
          leading: const MascotImage(MascotPose.yeoniCelebrate, height: 44),
          title: tr('모임 궁합'),
          subtitle: tr('여럿이 모이면 누구랑 누가 잘 맞을까요?'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  GroupCompatScreen(profile: widget.profile, date: widget.date),
            ),
          ),
        ),
        const SizedBox(height: Sp.sm),
        EntryTile(
          leading: const MascotImage(MascotPose.yeoniHeart, height: 44),
          title: tr('다른 사람과 보기'),
          subtitle: tr('최근 본 상대나 새 상대를 골라요'),
          onTap: () => setState(() => _result = null),
        ),
        const SizedBox(height: Sp.section),

        AppCard(
          child: Footnote(
            tr('• 궁합은 두 사람의 일간 오행 관계와 연지(띠) 관계, 서로의 오행 보완, '
                '그리고 보는 날의 일진으로 계산합니다.\n'
                '• 상대의 태어난 시간을 모르면 정오를 기준으로 봅니다. 시간을 넣으면 '
                '오행 분포가 조금 달라집니다.\n'
                '• 결과는 오락 목적의 창작 콘텐츠이며 어떠한 관계도 예측하거나 '
                '보장하지 않습니다.'),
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
///
/// 궁합 도전장처럼 상대 생년월일 없이 사주 요약만 있는 경우에도 같은 카드를 쓴다.
class CompatScoreCard extends StatelessWidget {
  const CompatScoreCard({
    super.key,
    required this.date,
    required this.score,
    required this.myLabel,
    required this.myAnimal,
    required this.partnerLabel,
    required this.partnerAnimal,
    required this.headline,
    required this.ohaengBond,
    required this.zhiBond,
    required this.complementCount,
  });

  CompatScoreCard.of(
    CompatResult r, {
    super.key,
    required this.myLabel,
    required this.partnerLabel,
  })  : date = r.date,
        score = r.score,
        myAnimal = r.mine.animal,
        partnerAnimal = r.theirs.animal,
        headline = r.headline,
        ohaengBond = r.ohaengBond,
        zhiBond = r.zhiBond,
        complementCount = r.complementCount;

  final DateTime date;
  final int score;
  final String myLabel;
  final String myAnimal;
  final String partnerLabel;
  final String partnerAnimal;
  final String headline;
  final OhaengBond ohaengBond;
  final ZhiBond zhiBond;
  final int complementCount;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(score);

    return AppCard(
      gradient: true,
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.xxl, Sp.xxl, Sp.xl),
      child: Column(
        children: [
          Text(
            tr('{y}년 {m}월 {d}일',
                {'y': date.year, 'm': date.month, 'd': date.day}),
            style: t.labelMedium,
          ),
          const SizedBox(height: Sp.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: _Name(myLabel, sub: myAnimal)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Sp.lg),
                child: Text('♡',
                    style: TextStyle(color: AppTheme.gold, fontSize: 20)),
              ),
              Flexible(child: _Name(partnerLabel, sub: partnerAnimal)),
            ],
          ),
          const SizedBox(height: Sp.xl),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$score',
                style: TextStyle(
                  color: color,
                  fontSize: 60,
                  fontWeight: FontWeight.w700,
                  height: 1,
                  letterSpacing: -2.5,
                ),
              ),
              const SizedBox(width: 2),
              Text(tr('점'), style: t.titleSmall?.copyWith(color: AppTheme.textDim)),
            ],
          ),
          const SizedBox(height: Sp.sm),
          Text(
            compatTierLabel(FortuneTier.of(score)),
            style: t.labelMedium?.copyWith(color: color, letterSpacing: 1.4),
          ),
          const SizedBox(height: Sp.lg),
          Text(
            headline,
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
              Pill(ohaengBondLabel[ohaengBond]!, color: AppTheme.goldSoft),
              Pill(zhiBondLabel[zhiBond]!, color: AppTheme.goldSoft),
              if (complementCount > 0)
                Pill(tr('오행 보완 {n}', {'n': complementCount}),
                    color: AppTheme.goldSoft),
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
        Text(tr('{animal}띠', {'animal': sub}), style: t.labelMedium),
      ],
    );
  }
}

/// 점수 구간별 연이의 포즈.
const _yeoniPose = <FortuneTier, MascotPose>{
  FortuneTier.great: MascotPose.yeoniCelebrate,
  FortuneTier.good: MascotPose.yeoniHeart,
  FortuneTier.fair: MascotPose.yeoniLetter,
  FortuneTier.caution: MascotPose.yeoniChallenge,
};

/// 이 점수인 이유: 가장 크게 움직인 항목 한 줄, 펼치면 네 항목의 가감 전부.
class CompatReasonCard extends StatelessWidget {
  const CompatReasonCard({super.key, required this.result});
  final CompatResult result;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final reason = compatReasonLine(result);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(keepWords(reason), semanticsLabel: reason, style: t.bodyLarge),
          const SizedBox(height: Sp.sm),
          Disclosure(
            label: tr('항목별로 보기'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final f in result.factors) ...[
                  const Divider(),
                  CompatFactorRow(factor: f),
                ],
                const Divider(),
                const SizedBox(height: Sp.md),
                const ScoreLimits(lines: compatScoreLimits),
                const SizedBox(height: Sp.md),
                Footnote(keepWords(tr(
                  '기본 {base}점에 위 항목을 더하고 빼며, '
                  '표시 점수는 {min}~{max}점 범위로 제한해요. '
                  '오늘의 일진은 보는 날마다 바뀌고, 나머지 셋은 두 사람의 사주로 정해져요. '
                  '점수는 실제 관계의 성공 확률이나 가치를 뜻하지 않아요.',
                  {
                    'base': compatBaseScore,
                    'min': compatMinScore,
                    'max': compatMaxScore,
                  },
                ))),
                const SizedBox(height: Sp.md),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CompatFactorRow extends StatelessWidget {
  const CompatFactorRow({super.key, required this.factor});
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
            style: t.titleSmall
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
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
          // 해설이 "왜"라면 장면은 "그래서 우리한테 생기는 일"이다.
          const SizedBox(height: Sp.xxl),
          Eyebrow(tr('이럴 때 부딪혀요'), color: AppTheme.goldSoft),
          for (final s in result.clashScenes) ...[
            const SizedBox(height: Sp.md),
            CompatSceneTile(scene: s),
          ],
          const SizedBox(height: Sp.xxl),
          Eyebrow(tr('이럴 때 잘 맞아요'), color: AppTheme.goldSoft),
          for (final s in result.goodScenes) ...[
            const SizedBox(height: Sp.md),
            CompatSceneTile(scene: s),
          ],
          const SizedBox(height: Sp.xxl),
          Eyebrow(tr('관계별로 보면'), color: AppTheme.goldSoft),
          for (final line in result.roleLines) ...[
            const SizedBox(height: Sp.md),
            Text(line.role, style: t.titleSmall),
            const SizedBox(height: Sp.xs),
            Text(line.text, style: t.bodyMedium),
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
                Eyebrow(tr('두 사람에게')),
                const SizedBox(height: Sp.sm),
                Text(result.advice,
                    style: t.bodyLarge?.copyWith(color: AppTheme.goldSoft)),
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
      title: tr('두 사람 이야기가 준비됐어요'),
      previews: [
        if (result.clashScenes.isNotEmpty)
          GatePreview(tr('이럴 때 부딪혀요'), result.clashScenes.first.scene),
        if (result.goodScenes.isNotEmpty)
          GatePreview(tr('이럴 때 잘 맞아요'), result.goodScenes.first.scene),
        if (result.roleLines.isNotEmpty)
          GatePreview(tr('관계별로 보면'), result.roleLines.first.text),
      ],
      benefits: [tr('화해법'), tr('오행·띠 해설')],
      loading: loading,
      onUnlock: onUnlock,
      child: body,
    );
  }
}

/// 공감 장면 한 칸. 장면 아래에 "이렇게 해보세요"를 붙인다.
class CompatSceneTile extends StatelessWidget {
  const CompatSceneTile({super.key, required this.scene});
  final CompatScene scene;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Sp.lg),
      decoration: BoxDecoration(
        color: AppTheme.inkLift,
        borderRadius: BorderRadius.circular(Rad.inner),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(scene.emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(scene.scene, style: t.bodyMedium),
                const SizedBox(height: Sp.sm),
                Text(
                  '→ ${scene.tip}',
                  style: t.bodyMedium?.copyWith(color: AppTheme.goldSoft),
                ),
              ],
            ),
          ),
        ],
      ),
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
    final name =
        partner.name.trim().isEmpty ? tr('이름 없음') : partner.name.trim();

    return EntryTile(
      title: name,
      subtitle: tr('{calendar} {y}년 {leap}{m}월 {d}일', {
            'calendar': partner.lunar ? tr('음력') : tr('양력'),
            'y': b.year,
            'leap': partner.leapMonth ? tr('윤') : '',
            'm': b.month,
            'd': b.day,
          }) +
          (partner.birthTimeLabel == null
              ? ''
              : ' · ${partner.birthTimeLabel}') +
          (partner.isValid ? '' : ' · ${tr('생일 확인 필요')}'),
      onTap: onTap,
      trailing: IconButton(
        tooltip: tr('목록에서 지우기'),
        icon:
            const Icon(Icons.close_rounded, size: 20, color: AppTheme.textDim),
        onPressed: onDelete,
      ),
    );
  }
}

/// 상대 정보 입력 시트. 온보딩과 같은 항목을 쓰지만 성별은 묻지 않는다
/// (궁합 계산에 쓰이지 않는데 남의 정보를 더 받을 이유가 없다).
class PartnerSheet extends StatefulWidget {
  const PartnerSheet({
    super.key,
    this.initial,
    required this.onSave,
    this.submitLabel,
  });

  final Profile? initial;
  final Future<void> Function(Profile) onSave;

  /// 버튼 문구. 없으면 '궁합 보기'.
  final String? submitLabel;

  @override
  State<PartnerSheet> createState() => _PartnerSheetState();
}

class _PartnerSheetState extends State<PartnerSheet> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _birthInput = BirthInputController(initial: widget.initial)
    ..addListener(_changed);
  bool _saving = false;
  String? _saveError;

  void _changed() => setState(() => _saveError = null);

  @override
  void dispose() {
    _name.dispose();
    _birthInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final profile = _birthInput.profile(
      name: _name.text.trim(),
      gender: widget.initial?.gender ?? Gender.unspecified,
    );
    if (profile == null || !profile.isValid) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.onSave(profile);
      if (mounted) Navigator.pop(context, profile);
    } catch (_) {
      if (mounted) {
        setState(() => _saveError =
            tr('저장에 실패했어요. 입력한 내용은 유지됩니다. 다시 시도해 주세요.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final profile = _birthInput.profile(name: _name.text.trim());

    return SafeArea(
      child: AbsorbPointer(
        absorbing: _saving,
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
                Text(tr('상대 정보'), style: t.titleMedium),
                const SizedBox(height: Sp.xxl),
                BirthInputFields(controller: _birthInput),
                const SizedBox(height: Sp.xxl),
                FieldLabel(tr('이름 또는 별칭')),
                TextField(
                  controller: _name,
                  onChanged: (_) => _changed(),
                  maxLength: 12,
                  textInputAction: TextInputAction.done,
                  style: t.titleSmall,
                  decoration: InputDecoration(
                    hintText: tr('비워두어도 괜찮아요'),
                    counterText: '',
                    fillColor: AppTheme.inkLift,
                  ),
                ),
                const SizedBox(height: Sp.section),
                if (_saveError != null || profile?.validationError != null)
                  Text(_saveError ?? profile!.validationError!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                FilledButton(
                  onPressed:
                      !_saving && profile?.isValid == true ? _save : null,
                  child: Text(_saving
                      ? tr('저장 중')
                      : widget.submitLabel ?? tr('궁합 보기')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 궁합에서는 '대길/길/평/주의'가 어색하다. 관계에 맞는 말로 바꿔 쓴다.
String compatTierLabel(FortuneTier tier) => switch (tier) {
      FortuneTier.great => tr('아주 좋음'),
      FortuneTier.good => tr('좋음'),
      FortuneTier.fair => tr('보통'),
      FortuneTier.caution => tr('조심'),
    };
