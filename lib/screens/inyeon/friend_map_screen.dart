import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/firebase_boot.dart';
import '../../core/inyeon_theme.dart';
import '../../core/lang.dart';
import '../../core/prefs.dart';
import '../../core/profile_session.dart';
import '../../core/today.dart';
import '../../data/content/relation_reading.dart';
import '../../data/profile.dart';
import '../../data/relation_role.dart';
import '../../data/remote/connection_repo.dart';
import '../../data/remote/people_snapshot.dart';
import '../../widgets/inyeon_map_view.dart';
import '../../widgets/mascot.dart';
import '../../widgets/relation_map.dart';
import '../profile_gate.dart';

/// One-depth view: every person opens only a basic sheet, never another map.
class FriendMapScreen extends StatefulWidget {
  const FriendMapScreen({
    super.key,
    required this.friend,
    required this.myProfile,
    this.viewStream,
  });

  final LinkPerson friend;

  /// Retained for existing callers. The live session, not this snapshot,
  /// authorizes access to member data.
  final Profile myProfile;

  @visibleForTesting
  final Stream<PeopleSnapshot<LinkPerson>> Function(String uid)? viewStream;

  @override
  State<FriendMapScreen> createState() => _FriendMapScreenState();
}

class _FriendMapScreenState extends State<FriendMapScreen> {
  late final String? _viewerUid;
  late final Stream<User?>? _authChanges;
  Stream<PeopleSnapshot<LinkPerson>>? _links;
  String? _friendUid;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    final auth = FirebaseBoot.ready ? FirebaseAuth.instance : null;
    _viewerUid = auth?.currentUser?.uid;
    _authChanges = auth?.authStateChanges();
  }

  bool _canRead(ProfileSession? session) {
    if (!mounted || !FirebaseBoot.ready || _viewerUid == null) return false;
    final user = FirebaseAuth.instance.currentUser;
    return user != null &&
        !user.isAnonymous &&
        user.uid == _viewerUid &&
        Prefs.instance.activeUid == _viewerUid &&
        session?.uid == _viewerUid &&
        session?.canUseSocial == true;
  }

  Widget _closed() => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Text(tr('계정과 프로필을 확인한 뒤 친구의 인연을 다시 열어 주세요.')),
      );

  @override
  Widget build(BuildContext context) {
    final session = ProfileSessionScope.of(context);
    return InyeonTheme.wrap(Builder(builder: (context) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('친구의 인연 지도'))),
        body: StreamBuilder<User?>(
          stream: _authChanges,
          builder: (context, authSnapshot) {
            if (authSnapshot.hasError || !_canRead(session)) {
              _links = null;
              return _closed();
            }
            if (_friendUid != widget.friend.uid) {
              _friendUid = widget.friend.uid;
              _links = null;
              _attempt++;
            }
            // Keep one stream per friend across rebuilds; retry is explicit.
            if (_links == null) {
              try {
                _links = (widget.viewStream ??
                    ConnectionRepo.instance.watchLinks)(widget.friend.uid);
              } catch (error, stack) {
                _links = Stream.error(error, stack);
              }
            }
            return StreamBuilder<PeopleSnapshot<LinkPerson>>(
              key: ValueKey('${widget.friend.uid}:$_attempt'),
              stream: _links,
              builder: (context, snapshot) {
                if (!_canRead(session)) return _closed();
                if (snapshot.hasError) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Align(
                            alignment: Alignment.centerLeft,
                            child: MascotImage(MascotPose.chorongSorry,
                                height: 112)),
                        const SizedBox(height: 16),
                        Text(tr('인연을 불러오지 못했어요.'),
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text(tr('연결 상태와 친구 연결 여부를 확인한 뒤 다시 시도해 주세요.')),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: () {
                            if (!_canRead(session)) return;
                            setState(() {
                              _links = null;
                              _attempt++;
                            });
                          },
                          child: Text(tr('다시 시도')),
                        ),
                      ],
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return MascotLoading(text: tr('인연을 불러오는 중이에요.'));
                }
                final friend = widget.friend;
                final nodes = [
                  for (final person in snapshot.data!.items)
                    MapNode(
                      id: person.uid,
                      name: person.name,
                      card: person.card,
                      isMe: person.uid == _viewerUid,
                      relation: dailyRelationOf(
                        me: friend.card,
                        other: person.card,
                        pairKey: connIdOf(friend.uid, person.uid),
                        date: Today.instance.date,
                      ),
                      link: person,
                    ),
                ];
                final report = snapshot.data!;
                return Column(children: [
                  if (report.fromCache ||
                      report.hasPendingWrites ||
                      report.issues.isNotEmpty)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * .3),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (report.fromCache)
                                Text(tr('기기에 저장된 목록을 표시하고 있어요. 서버 확인 중이에요.')),
                              if (report.hasPendingWrites)
                                Text(tr(
                                    '서버에서 확인되지 않은 변경이 있어요. 저장 완료를 뜻하지 않아요.')),
                              if (report.issues.isNotEmpty) ...[
                                Text(tr('정보 확인이 필요한 인연 {n}명', {'n': report.issues.length})),
                                for (final issue in report.issues)
                                  Text('${issue.safeName} · ${issue.label}'),
                                Text(tr(
                                    '친구에게 해당 인연의 프로필 확인을 요청한 뒤 다시 시도해 주세요.')),
                                TextButton(
                                    onPressed: () {
                                      if (!_canRead(session)) return;
                                      setState(() {
                                        _links = null;
                                        _attempt++;
                                      });
                                    },
                                    child: Text(tr('목록 다시 확인'))),
                              ],
                            ]),
                      ),
                    ),
                  Expanded(
                      child: InyeonMapView(
                    centerLabel: friend.displayName,
                    centerCard: friend.card,
                    centerCaption:
                        tr('방향과 대화 제안은 {name}님 기준이에요. 이름을 누르면 기본 정보만 볼 수 있어요.',
                            {'name': friend.displayName}),
                    nodes: nodes,
                    personSheet: false,
                    onTapNode: (node) {
                      if (_canRead(session)) {
                        _showPersonSheet(context, session!, node);
                      }
                    },
                  )),
                ]);
              },
            );
          },
        ),
      );
    }));
  }

  void _showPersonSheet(
      BuildContext context, ProfileSession session, MapNode node) {
    final friend = widget.friend;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => InyeonTheme.wrap(
        SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.85),
            child: StreamBuilder<User?>(
              stream: _authChanges,
              builder: (context, authSnapshot) => ListenableBuilder(
                listenable: session,
                builder: (context, _) {
                  if (authSnapshot.hasError ||
                      !_canRead(session) ||
                      widget.friend.uid != friend.uid) {
                    return _closed();
                  }
                  final text = Theme.of(context).textTheme;
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                            node.isMe
                                ? tr('{name} (나)', {'name': node.displayName})
                                : node.displayName,
                            style: text.titleLarge),
                        const SizedBox(height: 8),
                        Text(
                          tr('{gan}{element} 일간 · {animal}띠', {
                            'gan': node.card.gan.label,
                            'element': node.card.gan.ohaeng.label,
                            'animal': node.card.animal,
                          }),
                          style: text.bodyMedium,
                        ),
                        const SizedBox(height: 24),
                        Text(tr('{name}님 기준의 대화 제안', {'name': friend.displayName}),
                            style: text.bodyMedium),
                        const SizedBox(height: 8),
                        Text(node.relation.sector.readingTitle,
                            style: text.titleMedium),
                        const SizedBox(height: 8),
                        Text(node.relation.sector.readingAdvice,
                            style: text.bodyLarge),
                        const SizedBox(height: 24),
                        Text(tr('기본 정보만 볼 수 있어요. 이 화면에서는 다른 사람의 인연 지도로 이동하지 않아요.'),
                            style: text.bodySmall),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
