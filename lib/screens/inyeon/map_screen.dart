import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/auth_service.dart';
import '../../core/firebase_boot.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../core/today.dart';
import '../../data/profile.dart';
import '../../data/relation_role.dart';
import '../../data/remote/connection_repo.dart';
import '../../data/remote/contact_repo.dart';
import '../../data/remote/invite_repo.dart';
import '../../data/remote/user_repo.dart';
import '../../data/saju_card.dart';
import '../../widgets/banner_ad_slot.dart';
import '../../widgets/relation_map.dart';
import '../login_screen.dart';
import '../onboarding_screen.dart';
import 'invite_screen.dart';
import 'person_input_sheet.dart';
import 'relation_detail_screen.dart';

/// 인연 탭 — 이 앱의 차별점.
///
/// 상태 셋: Firebase 미구성 → 안내 / 미로그인 → 소개 + 로그인 유도 /
/// 로그인 → 지도. 지도는 links(회원 연결) + contacts(수동 등록)를 합쳐
/// 그린다. 날짜가 바뀌면 main.dart가 트리를 새로 만들므로 여기서는
/// 자정 처리를 신경 쓰지 않는다.
class InyeonMapScreen extends StatefulWidget {
  const InyeonMapScreen({super.key});

  @override
  State<InyeonMapScreen> createState() => _InyeonMapScreenState();
}

class _InyeonMapScreenState extends State<InyeonMapScreen> {
  Future<void> _startLogin() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
    if (ok != true || !mounted) return;

    final profile = Prefs.instance.profile;
    if (profile == null) return;
    try {
      await UserRepo.instance.upsertProfile(profile);
      await InviteRepo.instance.ensureMyCode(profile);
      // 재설치·재로그인 복구 경로 — 그 사이 로컬에서 바뀐 이름·카드를
      // 초대장과 친구들 지도에 다시 맞춘다.
      await ConnectionRepo.instance.syncMyCard(profile);
    } catch (_) {
      // 네트워크 문제 — 다음 진입 때 다시 시도된다.
    }
    if (mounted) await _maybeImportPartners();
  }

  /// 궁합 화면에서 보던 상대들을 지도 연락처로 한 번만 가져오기를 권한다.
  Future<void> _maybeImportPartners() async {
    final partners = Prefs.instance.partners;
    if (partners.isEmpty || Prefs.instance.partnersImported) return;
    await Prefs.instance.markPartnersImported();

    if (!mounted) return;
    final import_ = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.inkSoft,
        title: const Text('궁합 상대를 가져올까요?',
            style: TextStyle(color: AppTheme.text)),
        content: Text(
          '궁합에서 보던 ${partners.length}명을 인연 지도에 올려드릴게요. '
          '지금처럼 나만 볼 수 있어요.',
          style: const TextStyle(color: AppTheme.textDim, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('나중에', style: TextStyle(color: AppTheme.textDim)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('가져오기', style: TextStyle(color: AppTheme.gold)),
          ),
        ],
      ),
    );
    if (import_ != true) return;
    for (final partner in partners) {
      await ContactRepo.instance.add(partner);
    }
  }

  Future<void> _addContact() async {
    final person = await showPersonInputSheet(context);
    if (person == null) return;
    await ContactRepo.instance.add(person);
  }

  Future<void> _openInvite(Profile profile) async {
    final connectedName = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => InviteScreen(profile: profile)),
    );
    if (connectedName != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$connectedName님과 연결됐어요 🎉')),
      );
    }
  }

  Future<void> _editProfile(Profile profile) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OnboardingScreen(
          initial: profile,
          onDone: () => Navigator.pop(context),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    final updated = Prefs.instance.profile;
    if (updated != null && AuthService.instance.signedIn) {
      try {
        await UserRepo.instance.upsertProfile(updated);
        await ConnectionRepo.instance.syncMyCard(updated);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FirebaseBoot.ready) return const _UnavailableView();

    return StreamBuilder<User?>(
      stream: AuthService.instance.authState,
      builder: (context, snap) {
        final user = snap.data;
        if (user == null) return _LoginPitch(onStart: _startLogin);
        return _mapBody(user.uid);
      },
    );
  }

  Widget _mapBody(String uid) {
    final profile = Prefs.instance.profile!;
    final myCard = SajuCard.of(profile);
    final today = Today.instance.date;
    final yesterday = today.subtract(const Duration(days: 1));

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<LinkPerson>>(
              stream: ConnectionRepo.instance.watchLinks(uid),
              builder: (context, linkSnap) {
                return StreamBuilder<List<ManualContact>>(
                  stream: ContactRepo.instance.watch(),
                  builder: (context, contactSnap) {
                    if (!linkSnap.hasData && !linkSnap.hasError ||
                        !contactSnap.hasData && !contactSnap.hasError) {
                      return const Center(
                        child: CircularProgressIndicator(
                            strokeWidth: 2.4, color: AppTheme.gold),
                      );
                    }

                    final nodes = _buildNodes(
                      uid: uid,
                      myCard: myCard,
                      profile: profile,
                      links: linkSnap.data ?? const [],
                      contacts: contactSnap.data ?? const [],
                      today: today,
                      yesterday: yesterday,
                    );
                    return _mapList(profile, nodes, today);
                  },
                );
              },
            ),
          ),
          const BannerAdSlot(),
        ],
      ),
    );
  }

  List<MapNode> _buildNodes({
    required String uid,
    required SajuCard myCard,
    required Profile profile,
    required List<LinkPerson> links,
    required List<ManualContact> contacts,
    required DateTime today,
    required DateTime yesterday,
  }) {
    MapNode node({
      required String id,
      required String name,
      required SajuCard card,
      required String pairKey,
      LinkPerson? link,
      ManualContact? contact,
    }) {
      final now = dailyRelationOf(
          me: myCard, other: card, pairKey: pairKey, date: today);
      final before = dailyRelationOf(
          me: myCard, other: card, pairKey: pairKey, date: yesterday);
      return MapNode(
        id: id,
        name: name,
        card: card,
        relation: now,
        changed: now.roleLabel != before.roleLabel,
        isContact: contact != null,
        link: link,
        contact: contact,
      );
    }

    return [
      for (final person in links)
        node(
          id: person.uid,
          name: person.name,
          card: person.card,
          pairKey: connIdOf(uid, person.uid),
          link: person,
        ),
      for (final contact in contacts)
        node(
          id: 'contact:${contact.id}',
          name: contact.profile.name,
          card: SajuCard.of(contact.profile),
          pairKey: 'c|${contact.id}',
          contact: contact,
        ),
    ];
  }

  Widget _mapList(Profile profile, List<MapNode> nodes, DateTime today) {
    final t = Theme.of(context).textTheme;
    final sorted = [...nodes]
      ..sort((a, b) => b.relation.score.compareTo(a.relation.score));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${today.month}월 ${today.day}일', style: t.labelSmall),
                  const SizedBox(height: 2),
                  Text('오늘의 인연 지도', style: t.titleLarge),
                ],
              ),
            ),
            IconButton(
              tooltip: '지인 등록',
              icon: const Icon(Icons.person_add_alt_outlined,
                  color: AppTheme.textDim, size: 22),
              onPressed: _addContact,
            ),
            IconButton(
              tooltip: '초대',
              icon: const Icon(Icons.qr_code_2_rounded,
                  color: AppTheme.gold, size: 24),
              onPressed: () => _openInvite(profile),
            ),
          ],
        ),

        if (profile.name.trim().isEmpty) ...[
          const SizedBox(height: 12),
          _NoticeCard(
            text: '이름을 설정하면 연결된 친구의 지도에 내 이름이 보여요.',
            actionLabel: '이름 설정',
            onTap: () => _editProfile(profile),
          ),
        ],

        const SizedBox(height: 8),

        if (nodes.isEmpty)
          _EmptyState(
            onInvite: () => _openInvite(profile),
            onAddContact: _addContact,
          )
        else ...[
          RelationMap(
            centerLabel: profile.name,
            nodes: nodes,
            onTapNode: _openDetail,
            // 지도에 자리가 없어 빠진 사람도 아래 '오늘의 관계'에는 다 있다.
            overflowSuffix: "아래 '오늘의 관계'에 있어요",
          ),
          const SizedBox(height: 8),
          Text(
            '가까울수록 오늘 궁합이 좋은 사람이에요. 방향은 사주가 정한 관계라 '
            '바뀌지 않고, 역할은 그날의 일진에 따라 매일 달라져요.',
            style: t.labelSmall?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 24),
          Text('오늘의 관계', style: t.titleMedium),
          const SizedBox(height: 10),
          for (final node in sorted) ...[
            _NodeTile(node: node, onTap: () => _openDetail(node)),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  void _openDetail(MapNode node) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RelationDetailScreen(
          me: Prefs.instance.profile!,
          node: node,
          date: Today.instance.date,
        ),
      ),
    );
  }
}

class _NodeTile extends StatelessWidget {
  const _NodeTile({required this.node, required this.onTap});

  final MapNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.tierColor(node.relation.score);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: AppTheme.inkSoft,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: node.isContact ? Colors.transparent : color,
                border: node.isContact
                    ? Border.all(color: color.withValues(alpha: 0.8), width: 1.4)
                    : null,
              ),
              child: Text(
                node.displayName.characters.first,
                style: TextStyle(
                  color: node.isContact ? color : AppTheme.ink,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          node.displayName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.text,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (node.changed)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Text('✨', style: TextStyle(fontSize: 11)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    node.relation.roleLabel,
                    style:
                        const TextStyle(color: AppTheme.textDim, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            Text(
              '${node.relation.score}',
              style: TextStyle(
                  color: color, fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.text,
    required this.actionLabel,
    required this.onTap,
  });

  final String text;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    color: AppTheme.textDim, fontSize: 12.5, height: 1.4)),
          ),
          TextButton(
            onPressed: onTap,
            child: Text(actionLabel,
                style: const TextStyle(color: AppTheme.gold, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onInvite, required this.onAddContact});

  final VoidCallback onInvite;
  final VoidCallback onAddContact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 36),
      child: Column(
        children: [
          const Text('🌌', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 14),
          Text('아직 지도가 비어 있어요', style: t.titleLarge),
          const SizedBox(height: 8),
          Text(
            '가족, 친구, 동료를 초대하면 나를 중심으로\n'
            '매일 달라지는 인연 지도가 그려져요.',
            textAlign: TextAlign.center,
            style: t.bodyMedium,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onInvite,
            icon: const Icon(Icons.ios_share_rounded, size: 19),
            label: const Text('첫 인연 초대하기'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: onAddContact,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              side: const BorderSide(color: AppTheme.inkLift),
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text('아직 가입 안 한 지인 올리기',
                style: TextStyle(color: AppTheme.text)),
          ),
        ],
      ),
    );
  }
}

class _LoginPitch extends StatelessWidget {
  const _LoginPitch({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
        children: [
          const Text('🧭', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 16),
          Text('나를 중심으로 펼쳐지는\n오늘의 인연 지도', style: t.displaySmall),
          const SizedBox(height: 14),
          Text(
            '가족·친구·동료를 초대해 연결하면, 사주로 계산한 관계가 '
            '360도 지도에 그려져요.\n\n'
            '오늘 나를 돕는 귀인은 누구인지, 내가 힘이 되어줄 사람은 누구인지 — '
            '일진이 바뀌는 매일 아침, 지도가 다시 그려집니다.',
            style: t.bodyLarge,
          ),
          const SizedBox(height: 28),
          FilledButton(onPressed: onStart, child: const Text('시작하기')),
          const SizedBox(height: 14),
          Text(
            '친구에게는 이름과 사주 요약만 보여요. 생년월일은 공개되지 않아요.',
            textAlign: TextAlign.center,
            style: t.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _UnavailableView extends StatelessWidget {
  const _UnavailableView();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🔌', style: TextStyle(fontSize: 40)),
            const SizedBox(height: 14),
            Text('인연 지도를 준비 중이에요', style: t.titleLarge),
            const SizedBox(height: 8),
            Text(
              '지금은 서버에 연결할 수 없어요.\n오늘의 운세와 타로는 그대로 볼 수 있어요.',
              textAlign: TextAlign.center,
              style: t.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
