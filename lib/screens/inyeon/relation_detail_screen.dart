import 'package:flutter/material.dart';

import '../../core/ad_service.dart';
import '../../core/auth_service.dart';
import '../../core/firebase_boot.dart';
import '../../core/inyeon_theme.dart';
import '../../core/lang.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../data/compatibility.dart';
import '../../data/content/relation_reading.dart';
import '../../data/profile.dart';
import '../../data/relation_role.dart';
import '../../data/remote/connection_repo.dart';
import '../../data/remote/contact_repo.dart';
import '../../data/saju_card.dart';
import '../../widgets/contact_pending_panel.dart';
import '../../widgets/contact_ui.dart';
import '../../widgets/relation_map.dart';
import '../../widgets/reward_gate.dart';
import '../../widgets/ui.dart';
import '../profile_gate.dart';
import 'friend_map_screen.dart';
import 'person_input_sheet.dart';

/// 고정 오행의 대화 관점과 날짜별 궁합 점수를 구분해 보여준다.
class RelationDetailScreen extends StatelessWidget {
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
  Widget build(BuildContext context) =>
      InyeonTheme.wrap(_RelationDetailContent(me: me, node: node, date: date));
}

class _RelationDetailContent extends StatefulWidget {
  const _RelationDetailContent(
      {required this.me, required this.node, required this.date});
  final Profile me;
  final MapNode node;
  final DateTime date;

  @override
  State<_RelationDetailContent> createState() => _RelationDetailScreenState();
}

class _RelationDetailScreenState extends State<_RelationDetailContent> {
  late final String? _viewerUid;
  late bool _unlocked =
      Prefs.instance.isUnlocked(Prefs.featureRelation, widget.date);
  bool _showingAd = false;
  bool _managing = false;

  @override
  void initState() {
    super.initState();
    _viewerUid = Prefs.instance.activeUid;
  }

  bool get _viewerIsCurrent {
    if (!mounted || Prefs.instance.activeUid != _viewerUid) return false;
    final session = ProfileSessionScope.of(context);
    if (session != null && session.uid != _viewerUid) return false;
    return !FirebaseBoot.ready || AuthService.instance.user?.uid == _viewerUid;
  }

  MapNode get node => widget.node;

  /// 상세 해석을 섹션으로 나눈다. 잠금 안내의 미리보기도 이 제목을 그대로 쓴다.
  /// 줄 순서는 두 엔진 모두 오행 → 띠 → 오행 보완(+ 직접 등록은 마지막 조언).
  List<GatePreview> get _deepSections {
    final List<String> lines;
    if (node.isContact) {
      final r = compatibilityOf(
        me: widget.me,
        partner: node.contact!.profile,
        date: widget.date,
      );
      lines = [...r.deepLines, r.advice];
    } else {
      lines = relationDeepLinesOf(SajuCard.of(widget.me), node.card);
    }
    return [
      for (var i = 0; i < lines.length; i++)
        GatePreview(
            i < _deepTitles.length ? _deepTitles[i] : tr('두 사람에게'), lines[i]),
    ];
  }

  static List<String> get _deepTitles =>
      [tr('일간 오행으로 보면'), tr('띠로 보면'), tr('서로 채워 주는 기운')];

  Future<void> _unlock() async {
    if (_showingAd || _managing || _unlocked || !_viewerIsCurrent) return;
    setState(() => _showingAd = true);
    // 시작 전 재고 없음만 fail-open. 광고 취소·동의 철회와 구분한다.
    final hadReadyAd = AdService.instance.isRewardedReady;
    try {
      final earned = await AdService.instance.showRewarded();
      if (!_viewerIsCurrent || (hadReadyAd && !earned)) return;
      await Prefs.instance.unlock(Prefs.featureRelation, widget.date);
      if (!mounted || !_viewerIsCurrent) return;
      setState(() => _unlocked = true);
      if (!earned) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(RewardGate.loadFailMessage)),
        );
      }
    } catch (_) {
      if (mounted && _viewerIsCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('상세 해석을 열지 못했어요. 다시 시도해 주세요.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _showingAd = false);
    }
  }

  Future<void> _disconnect() async {
    if (_managing || _showingAd || !_viewerIsCurrent) return;
    final session = ProfileSessionScope.of(context);
    if (session?.canUseSocial != true) return;
    final uid = session!.uid!;
    final link = node.link!;
    setState(() => _managing = true);
    try {
      final baseline = await ConnectionRepo.instance.prepareDisconnect(link.uid,
          expectedUid: uid,
          expectedCreatedAt: link.createdAt,
          expectedLinkRaw: link.raw);
      if (!mounted ||
          !_viewerIsCurrent ||
          !session.canUseSocial ||
          session.uid != uid) {
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => ContactOwnerView(
            uid: uid,
            builder: (_, canWrite) => AlertDialog(
                  title: Text(tr('연결을 끊을까요?')),
                  content: Text(
                    tr('{name}님과의 연결이 양쪽 인연 목록에서 사라져요. '
                        '다시 연결하려면 초대코드가 필요해요.',
                        {'name': node.displayName}),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(tr('취소')),
                    ),
                    TextButton(
                      onPressed:
                          canWrite ? () => Navigator.pop(context, true) : null,
                      child: Text(tr('연결 끊기')),
                    ),
                  ],
                )),
      );
      if (confirmed != true || !_viewerIsCurrent) return;
      AuthService.instance.requireUser(uid);
      if (!session.canUseSocial || session.uid != uid) return;
      await ConnectionRepo.instance
          .disconnect(link.uid, baseline: baseline, expectedUid: uid);
      if (mounted &&
          _viewerIsCurrent &&
          session.canUseSocial &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted && _viewerIsCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(contactUserError(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _managing = false);
    }
  }

  Future<void> _editContact() async {
    if (_managing || _showingAd || !_viewerIsCurrent) return;
    final session = ProfileSessionScope.of(context);
    if (session?.canUseSocial != true) return;
    final uid = session!.uid!;
    Future<ContactWriteResult>? saving;
    setState(() => _managing = true);
    try {
      final edited = await showPersonInputSheet(
        context,
        expectedUid: uid,
        initial: node.contact!.profile,
        title: tr('지인 정보 수정'),
        onContactSave: (profile) => saving = () async {
          if (!_viewerIsCurrent ||
              !session.canUseSocial ||
              session.uid != uid) {
            throw StateError(tr('계정과 프로필을 다시 확인해 주세요.'));
          }
          AuthService.instance.requireUser(uid);
          final result = await ContactRepo.instance.update(
              node.contact!.id, profile,
              expectedBase: node.contact!, expectedUid: uid);
          if (!_viewerIsCurrent ||
              !session.canUseSocial ||
              session.uid != uid) {
            throw StateError(tr('계정과 프로필을 다시 확인해 주세요.'));
          }
          return result;
        }(),
      );
      if (edited == null || !mounted || !_viewerIsCurrent) return;
      if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
    } finally {
      // Dismissing the sheet does not cancel its in-flight server write.
      try {
        await saving;
      } catch (_) {
        // The sheet owns save-error feedback and preserves the draft.
      }
      if (mounted) setState(() => _managing = false);
    }
  }

  Future<void> _removeContact() async {
    if (_managing || _showingAd || !_viewerIsCurrent) return;
    final session = ProfileSessionScope.of(context);
    if (session?.canUseSocial != true) return;
    final uid = session!.uid!;
    setState(() => _managing = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => ContactOwnerView(
            uid: uid,
            builder: (_, canWrite) => AlertDialog(
                  title: Text(tr('지인을 삭제할까요?')),
                  content:
                      Text(tr('{name}님의 직접 등록한 정보가 내 목록에서 삭제돼요.',
                          {'name': node.displayName})),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(tr('취소'))),
                    TextButton(
                        onPressed: canWrite
                            ? () => Navigator.pop(context, true)
                            : null,
                        child: Text(tr('삭제'))),
                  ],
                )),
      );
      if (confirmed != true ||
          !_viewerIsCurrent ||
          !session.canUseSocial ||
          session.uid != uid) {
        return;
      }
      AuthService.instance.requireUser(uid);
      final result = await ContactRepo.instance.remove(node.contact!.id,
          expectedBase: node.contact!, expectedUid: uid);
      if (mounted &&
          _viewerIsCurrent &&
          session.canUseSocial &&
          session.uid == uid &&
          ModalRoute.of(context)?.isCurrent == true) {
        if (result.status == ContactWriteStatus.superseded) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text(contactSupersededNotice)));
        }
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted && _viewerIsCurrent) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(contactUserError(error)),
        ));
      }
    } finally {
      if (mounted) setState(() => _managing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final relation = node.relation;
    final session = ProfileSessionScope.of(context);
    if (!_viewerIsCurrent) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('관계 해석'))),
        body: SafeArea(
          child: Center(
              child: ProfileNotice(
            message: tr('계정이 변경됐어요. 인연 목록에서 다시 열어 주세요.'),
          )),
        ),
      );
    }
    final busy = _managing || _showingAd;

    return Scaffold(
      appBar: AppBar(title: Text(tr('관계 해석'))),
      body: SafeArea(
        child: Center(
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                  children: [
                    Text(node.displayName, style: t.headlineLarge),
                    if (node.isContact && _viewerUid != null)
                      ContactPendingPanel(
                          uid: _viewerUid, contactId: node.contact!.id),
                    const SizedBox(height: 6),
                    Text(
                        tr('{kind} · {y}년 {m}월 {d}일', {
                          'kind': node.isContact ? tr('직접 등록') : tr('친구 연결'),
                          'y': widget.date.year,
                          'm': widget.date.month,
                          'd': widget.date.day,
                        }),
                        style: t.bodyMedium),
                    const SizedBox(height: 30),
                    Text(tr('사주로 살펴본 대화의 관점'),
                        style: t.labelMedium?.copyWith(color: colors.primary)),
                    const SizedBox(height: 10),
                    Text(relation.sector.readingTitle, style: t.headlineSmall),
                    const SizedBox(height: 14),
                    Text(relation.sector.readingAdvice, style: t.bodyLarge),
                    const SizedBox(height: 10),
                    Text(tr('두 사람의 고정된 오행 관계를 참고한 대화 제안이에요.'),
                        style: t.labelMedium),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                          color: colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('오늘 궁합'), style: t.bodyMedium),
                          const SizedBox(height: 8),
                          Text.rich(TextSpan(children: [
                            TextSpan(
                                text: '${relation.score}',
                                style: t.headlineLarge),
                            TextSpan(text: ' / 100', style: t.bodyMedium),
                          ])),
                          const SizedBox(height: 10),
                          Text(
                              tr('생년 정보와 오늘의 일진을 바탕으로 계산했어요. 실제 관계를 평가하는 점수는 아니에요.'),
                              style: t.labelMedium),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(tr('점수 계산 기준'), style: t.titleMedium),
                      subtitle: Text(tr('일간 오행 · 띠 관계 · 오행 보완 · 일진'),
                          style: t.labelMedium),
                      children: [
                        for (final factor in relation.compat.factors)
                          _FactorRow(factor: factor)
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(tr('두 사람의 상세 해석'), style: t.titleMedium),
                    const SizedBox(height: 8),
                    Text(
                        node.isContact
                            ? tr('입력한 생년 정보를 바탕으로 오행과 띠의 관계를 자세히 살펴봐요.')
                            : tr('공유된 사주 요약으로 두 사람의 고정된 오행과 띠의 관계를 살펴봐요.'),
                        style: t.bodyMedium),
                    const SizedBox(height: 16),
                    if (_unlocked && _viewerIsCurrent)
                      for (final section in _deepSections)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Eyebrow(section.title),
                                const SizedBox(height: Sp.sm),
                                Text(section.line, style: t.bodyLarge),
                              ],
                            ))
                    else
                      // 잠금은 초롱이 맡는다. 해석은 그리지 않고 섹션 제목과 흐린 첫 줄만
                      // 보여 준다 — 짧은 해석 위에 막을 덮으면 안내가 넘친다.
                      AppCard(
                        gradient: true,
                        accent: true,
                        padding: const EdgeInsets.all(Sp.xxl),
                        child: RewardGate(
                          title: tr('상세 해석이 준비됐어요'),
                          previews: _deepSections.take(3).toList(),
                          benefits: const [],
                          loading: _showingAd,
                          // 인연 관리 중에 눌러도 _unlock이 스스로 막는다.
                          onUnlock: _unlock,
                          dense: true,
                        ),
                      ),
                    const SizedBox(height: 24),
                    if (!_viewerIsCurrent || session?.canUseSocial != true)
                      ProfileNotice(
                        message:
                            session?.error ?? tr('서버 프로필을 확인한 뒤 인연을 이용할 수 있어요.'),
                        session: session,
                      )
                    else if (!node.isContact && node.link != null) ...[
                      OutlinedButton.icon(
                        onPressed: busy
                            ? null
                            : () {
                                if (_managing ||
                                    _showingAd ||
                                    !_viewerIsCurrent ||
                                    !session!.canUseSocial) {
                                  return;
                                }
                                InyeonTheme.push(
                                    context,
                                    FriendMapScreen(
                                      friend: node.link!,
                                      myProfile: widget.me,
                                    ));
                              },
                        icon: const Icon(Icons.explore_outlined, size: 20),
                        label: Text(tr('{name}님의 인연 지도 보기', {'name': node.displayName})),
                      ),
                      const SizedBox(height: Sp.sm),
                      Text(tr('인연 관리'), style: t.titleMedium),
                      const SizedBox(height: Sp.sm),
                      OutlinedButton(
                          onPressed: busy ? null : _disconnect,
                          child: Text(tr('연결 끊기'))),
                    ] else if (node.isContact) ...[
                      Text(tr('인연 관리'), style: t.titleMedium),
                      const SizedBox(height: Sp.sm),
                      OutlinedButton.icon(
                        onPressed: busy ? null : _editContact,
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        label: Text(tr('정보 수정')),
                      ),
                      const SizedBox(height: Sp.sm),
                      OutlinedButton(
                          onPressed: busy ? null : _removeContact,
                          child: Text(tr('지도에서 삭제'))),
                    ],
                  ],
                ))),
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
    final colors = Theme.of(context).colorScheme;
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
                Text(factor.text, style: t.bodyMedium),
              ],
            ),
          ),
          const SizedBox(width: Sp.lg),
          Text(
            '${positive ? '+' : ''}${factor.delta}',
            style: t.titleSmall?.copyWith(
              color: positive ? colors.primary : colors.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
