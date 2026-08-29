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
import '../../widgets/relation_map.dart';
import '../../widgets/score_ring.dart';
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
          const SnackBar(content: Text('지금은 영상을 불러올 수 없어 그대로 열어드렸어요')),
        );
      }
    }
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.inkSoft,
        title: const Text('연결을 끊을까요?', style: TextStyle(color: AppTheme.text)),
        content: Text(
          '${node.displayName}님과의 연결이 양쪽 지도에서 사라져요. '
          '다시 연결하려면 초대코드가 필요해요.',
          style: const TextStyle(color: AppTheme.textDim, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소', style: TextStyle(color: AppTheme.textDim)),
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
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
          children: [
            // ── 오늘의 역할 ────────────────────────────
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.inkLift,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(relation.sector.title,
                    style: const TextStyle(
                        color: AppTheme.goldSoft, fontSize: 12.5)),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              relation.roleLabel,
              textAlign: TextAlign.center,
              style: t.displaySmall?.copyWith(fontSize: 26),
            ),
            const SizedBox(height: 8),
            Text(relation.line,
                textAlign: TextAlign.center, style: t.bodyLarge),
            if (node.changed) ...[
              const SizedBox(height: 8),
              const Text(
                '✨ 어제와 역할이 달라졌어요',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.gold, fontSize: 12.5),
              ),
            ],

            const SizedBox(height: 24),
            Center(
                child: ScoreRing(
                    score: relation.score, label: '오늘 궁합', size: 150)),
            const SizedBox(height: 24),

            // ── 근거 — 이 앱의 차별점이므로 숨기지 않는다 ──
            Text('왜 이런 관계인가요?', style: t.titleMedium),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.inkSoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  for (final f in relation.compat.factors) ...[
                    _FactorRow(factor: f),
                    if (f != relation.compat.factors.last)
                      const Divider(color: AppTheme.inkLift, height: 20),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── 심층 해설 (리워드) ─────────────────────
            Text('두 사람의 깊은 이야기', style: t.titleMedium),
            const SizedBox(height: 12),
            if (_unlocked)
              Builder(builder: (context) {
                final lines = _deepLines;
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.inkSoft,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in lines) ...[
                        Text(line, style: t.bodyLarge),
                        if (line != lines.last) const SizedBox(height: 14),
                      ],
                    ],
                  ),
                );
              })
            else
              InkWell(
                onTap: _showingAd ? null : _unlock,
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2E2A5C), Color(0xFF3E3468)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border:
                        Border.all(color: AppTheme.gold.withValues(alpha: 0.28)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '오행이 만드는 케미, 조심할 순간까지',
                              style: TextStyle(
                                color: AppTheme.text,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _showingAd
                                  ? '영상을 불러오는 중...'
                                  : '짧은 영상 하나로 오늘 하루 모든 인연의\n깊은 이야기가 열립니다',
                              style: const TextStyle(
                                  color: AppTheme.textDim,
                                  fontSize: 12.5,
                                  height: 1.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppTheme.gold,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(Icons.lock_open_rounded,
                            color: AppTheme.ink, size: 20),
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 28),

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
                icon: const Icon(Icons.explore_outlined, size: 19),
                label: Text('${node.displayName}님의 인연 지도 보기'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _disconnect,
                child: const Text('연결 끊기',
                    style: TextStyle(color: AppTheme.textDim, fontSize: 13.5)),
              ),
            ] else if (node.isContact) ...[
              OutlinedButton.icon(
                onPressed: _editContact,
                icon: const Icon(Icons.edit_outlined,
                    color: AppTheme.text, size: 18),
                label: const Text('정보 수정',
                    style: TextStyle(color: AppTheme.text)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  side: const BorderSide(color: AppTheme.inkLift),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _removeContact,
                child: const Text('지도에서 삭제',
                    style: TextStyle(color: AppTheme.textDim, fontSize: 13.5)),
              ),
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
    final positive = factor.delta >= 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(factor.label,
                  style: const TextStyle(
                      color: AppTheme.textDim, fontSize: 12)),
              const SizedBox(height: 3),
              Text(factor.text,
                  style: const TextStyle(
                      color: AppTheme.text, fontSize: 13.5, height: 1.5)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '${positive ? '+' : ''}${factor.delta}',
          style: TextStyle(
            color: positive ? AppTheme.gold : AppTheme.tierCaution,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
