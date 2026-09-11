import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/today.dart';
import '../../data/profile.dart';
import '../../data/relation_role.dart';
import '../../data/remote/connection_repo.dart';
import '../../widgets/relation_map.dart';
import '../../widgets/ui.dart';

/// 친구의 인연 지도. 여기가 끝 — 친구의 친구를 눌러도 간단한 정보 시트만
/// 열리고 그 사람의 지도로는 못 들어간다(1-depth). UI에서 안 여는 것에
/// 더해, 서버 규칙이 애초에 그 사람의 links 읽기를 거부한다.
class FriendMapScreen extends StatelessWidget {
  const FriendMapScreen({
    super.key,
    required this.friend,
    required this.myProfile,
  });

  final LinkPerson friend;
  final Profile myProfile;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final today = Today.instance.date;
    final myUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(title: Text('${friend.displayName}님의 인연 지도')),
      body: SafeArea(
        child: StreamBuilder<List<LinkPerson>>(
          stream: ConnectionRepo.instance.watchLinks(friend.uid),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Text('지도를 불러오지 못했어요', style: t.bodyMedium),
              );
            }
            if (!snap.hasData) {
              return const Center(
                child: CircularProgressIndicator(strokeWidth: 2.4),
              );
            }

            final nodes = [
              for (final person in snap.data!)
                MapNode(
                  id: person.uid,
                  name: person.name,
                  card: person.card,
                  isMe: person.uid == myUid,
                  // 역할은 친구 기준 — 친구의 카드가 지도의 중심이다.
                  relation: dailyRelationOf(
                    me: friend.card,
                    other: person.card,
                    pairKey: connIdOf(friend.uid, person.uid),
                    date: today,
                  ),
                  link: person,
                ),
            ];

            return ListView(
              padding: Sp.pageInsets,
              children: [
                Footnote('방향과 역할은 ${friend.displayName}님 기준이에요', center: true),
                const SizedBox(height: Sp.sm),
                RelationMap(
                  centerLabel: friend.name,
                  centerCard: friend.card,
                  nodes: nodes,
                  onTapNode: (node) => _showPersonSheet(context, node),
                ),
                if (nodes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Sp.xxl),
                    child: Text(
                      '아직 연결된 인연이 없어요',
                      textAlign: TextAlign.center,
                      style: t.bodyMedium,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showPersonSheet(BuildContext context, MapNode node) {
    final t = Theme.of(context).textTheme;
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: sheetInsets,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(node.isMe ? '나' : node.displayName, style: t.titleMedium),
              const SizedBox(height: Sp.xs),
              Text(
                '${node.card.gan.label}${node.card.gan.ohaeng.label}'
                '(${node.card.gan.ohaeng.hanja}) 일간 · ${node.card.animal}띠',
                style: t.bodySmall,
              ),
              const SizedBox(height: Sp.xl),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(Sp.lg),
                decoration: BoxDecoration(
                  color: AppTheme.inkLift,
                  borderRadius: BorderRadius.circular(Rad.inner),
                ),
                child: Text(
                  '오늘 ${friend.displayName}님에게 「${node.relation.roleLabel}」',
                  style: t.bodyLarge?.copyWith(color: AppTheme.goldSoft),
                ),
              ),
              const SizedBox(height: Sp.lg),
              const Footnote('여기까지만 보여드려요. 인연 지도는 서로 연결된 사이에서만 열려요.'),
            ],
          ),
        ),
      ),
    );
  }
}
