import 'package:flutter/material.dart';

import '../../core/ad_service.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../data/compatibility.dart';
import '../../data/profile.dart';
import '../../data/relation_role.dart';
import '../../data/remote/connection_repo.dart';
import '../../data/remote/contact_repo.dart';
import '../../data/saju_card.dart';
import '../../widgets/ohaeng_character.dart';
import '../../widgets/relation_map.dart';
import '../../widgets/reward_gate.dart';
import '../../widgets/score_ring.dart';
import '../../widgets/ui.dart';
import 'friend_map_screen.dart';
import 'person_input_sheet.dart';

/// 지도의 노드 하나를 눌렀을 때 — 이 사람과 나의 오늘.
///
/// 심층 해설은 궁합 화면과 같은 리워드 게이트를 쓰되 잠금 키는 분리한다
/// (기능별 분리 원칙 — prefs.dart 참고). 회원 연결은 카드만으로 해설을
/// 만들고, 수동 연락처는 생일을 아니까 기존 궁합 엔진을 그대로 쓴다.
class RelationDetailScreen extends StatefulWidget {
  const RelationDetailScreen({
    super.key,
    required this.me,
    required this.node,
    required this.date,
  });

  final Profile me;
  final MapNode node;
  final DateTime date;

  @override
  State<RelationDetailScreen> createState() => _RelationDetailScreenState();
}

class _RelationDetailScreenState extends State<RelationDetailScreen> {
  late bool _unlocked =
      Prefs.instance.isUnlocked(Prefs.featureRelation, widget.date);
  bool _showingAd = false;

  MapNode get node => widget.node;

  List<String> get _deepLines {
    if (node.isContact) {
      final r = compatibilityOf(
        me: widget.me,
        partner: node.contact!.profile,
        date: widget.date,
      );
      return [...r.deepLines, r.advice];
    }
    return relationDeepLinesOf(SajuCard.of(widget.me), node.card);
  }

  Future<void> _unlock() async {
    setState(() => _showingAd = true);
    final earned = await AdService.instance.showRewarded();
    if (!mounted) return;
    setState(() => _showingAd = false);

    if (earned) {
      await Prefs.instance.unlock(Prefs.featureRelation, widget.date);
      if (mounted) setState(() => _unlocked = true);
      return;
    }

    // 궁합·상세운세와 같은 fail-open — 광고 재고 없음이 앱 고장으로 보이면 안 된다.
    if (!AdService.instance.isRewardedReady) {
      await Prefs.instance.unlock(Prefs.featureRelation, widget.date);
      if (mounted) {
        setState(() => _unlocked = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
        );
      }
    }
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('연결을 끊을까요?'),
        content: Text(
          '${node.displayName}님과의 연결이 양쪽 지도에서 사라져요. '
          '다시 연결하려면 초대코드가 필요해요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('연결 끊기', style: TextStyle(color: AppTheme.gold)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ConnectionRepo.instance.disconnect(node.link!.uid);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('연결을 끊지 못했어요. 잠시 후 다시 시도해 주세요.')),
        );
      }
    }
  }

  Future<void> _editContact() async {
    final edited = await showPersonInputSheet(
      context,
      initial: node.contact!.profile,
      title: '지인 정보 수정',
    );
    if (edited == null || !mounted) return;
    await ContactRepo.instance.update(node.contact!.id, edited);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _removeContact() async {
    await ContactRepo.instance.remove(node.contact!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final relation = node.relation;

    return Scaffold(
      appBar: AppBar(title: Text(node.displayName)),
      body: SafeArea(
        child: ListView(
          padding: Sp.pageInsets,
          children: [
            // ── 오늘의 역할 ────────────────────────────
            const SizedBox(height: Sp.sm),
            Center(
              child: OhaengCharacter(
                element: node.card.gan.ohaeng,
                seed: node.id,
                size: 96,
                ring: AppTheme.tierColor(relation.score),
                dashedRing: node.isContact,
                sparkle: relation.score >= 80,
              ),
            ),
            const SizedBox(height: Sp.lg),
            Center(child: Pill(relation.sector.title, color: AppTheme.goldSoft)),
            const SizedBox(height: Sp.lg),
            Text(
              relation.roleLabel,
              textAlign: TextAlign.center,
              style: t.headlineSmall,
            ),
            const SizedBox(height: Sp.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              child: Text(relation.line,
                  textAlign: TextAlign.center, style: t.bodyLarge),
            ),
            if (node.changed) ...[
              const SizedBox(height: Sp.md),
              Text(
                '✨ 어제와 역할이 달라졌어요',
                textAlign: TextAlign.center,
                style: t.labelMedium?.copyWith(color: AppTheme.gold),
              ),
            ],

            const SizedBox(height: Sp.section),
            Center(
                child: ScoreRing(
                    score: relation.score, label: '오늘 궁합', size: 160)),
            const SizedBox(height: Sp.section),

            // ── 근거 — 이 앱의 차별점이므로 숨기지 않는다 ──
            const SectionHeader('왜 이런 관계인가요?'),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.xs),
              child: Column(
                children: [
                  for (final f in relation.compat.factors) ...[
                    _FactorRow(factor: f),
                    if (f != relation.compat.factors.last) const Divider(),
                  ],
                ],
              ),
            ),

            const SizedBox(height: Sp.section),

            // ── 심층 해설 (리워드) ─────────────────────
            const SectionHeader('두 사람의 깊은 이야기'),
            if (_unlocked)
              Builder(builder: (context) {
                final lines = _deepLines;
                return AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in lines) ...[
                        Text(line, style: t.bodyLarge),
                        if (line != lines.last) const SizedBox(height: Sp.lg),
                      ],
                    ],
                  ),
                );
              })
            else
              AppCard(
                gradient: true,
                accent: true,
                padding: const EdgeInsets.all(Sp.xxl),
                child: RewardGate(
                  title: '오행이 만드는 케미, 조심할 순간까지',
                  benefits: const ['오행 관계', '띠 관계', '오늘의 조언'],
                  loading: _showingAd,
                  onUnlock: _unlock,
                  dense: true,
                ),
              ),

            const SizedBox(height: Sp.section),

            // ── 행동 ──────────────────────────────────
            if (!node.isContact && node.link != null) ...[
              FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FriendMapScreen(
                      friend: node.link!,
                      myProfile: widget.me,
                    ),
                  ),
                ),
                icon: const Icon(Icons.explore_outlined, size: 20),
                label: Text('${node.displayName}님의 인연 지도 보기'),
              ),
              const SizedBox(height: Sp.sm),
              TextButton(onPressed: _disconnect, child: const Text('연결 끊기')),
            ] else if (node.isContact) ...[
              OutlinedButton.icon(
                onPressed: _editContact,
                icon: const Icon(Icons.edit_outlined, size: 20),
                label: const Text('정보 수정'),
              ),
              const SizedBox(height: Sp.sm),
              TextButton(onPressed: _removeContact, child: const Text('지도에서 삭제')),
            ],
          ],
        ),
      ),
    );
  }
}

class _FactorRow extends StatelessWidget {
  const _FactorRow({required this.factor});
  final CompatFactor factor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final positive = factor.delta >= 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(factor.label, style: t.labelMedium),
                const SizedBox(height: Sp.xs),
                Text(factor.text, style: t.bodyMedium?.copyWith(color: AppTheme.text)),
              ],
            ),
          ),
          const SizedBox(width: Sp.lg),
          Text(
            '${positive ? '+' : ''}${factor.delta}',
            style: t.titleSmall?.copyWith(
              color: positive ? AppTheme.gold : AppTheme.tierCaution,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
