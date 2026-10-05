import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/auth_service.dart';
import '../../core/daily_notice.dart';
import '../../core/firebase_boot.dart';
import '../../core/install_invite.dart';
import '../../core/invite_pass.dart';
import '../../core/inyeon_theme.dart';
import '../../core/lang.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../core/today.dart';
import '../../core/weekly_landing.dart';
import '../../data/content/relation_reading.dart';
import '../../data/profile.dart';
import '../../data/relation_role.dart';
import '../../data/remote/connection_repo.dart';
import '../../data/remote/contact_repo.dart';
import '../../data/remote/people_snapshot.dart';
import '../../data/saju_card.dart';
import '../../data/weekly_report.dart';
import '../../widgets/banner_ad_slot.dart';
import '../../widgets/contact_pending_panel.dart';
import '../../widgets/contact_ui.dart';
import '../../widgets/person_read_issue_tile.dart';
import '../../widgets/inyeon_map_view.dart';
import '../../widgets/mascot.dart';
import '../../widgets/relation_map.dart';
import '../../widgets/ui.dart';
import '../login_screen.dart';
import '../onboarding_screen.dart';
import '../profile_gate.dart';
import '../weekly_report_screen.dart';
import 'invite_screen.dart';
import 'person_input_sheet.dart';
import 'relation_detail_screen.dart';

/// The default Inyeon view is a directory; the diagram is a secondary route.
class InyeonMapScreen extends StatelessWidget {
  const InyeonMapScreen({super.key});

  @override
  Widget build(BuildContext context) => InyeonTheme.wrap(const _Directory());
}

class _Directory extends StatefulWidget {
  const _Directory();
  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> {
  Stream<User?>? _auth;
  Stream<PeopleSnapshot<LinkPerson>>? _links;
  Stream<PeopleSnapshot<ManualContact>>? _contacts;
  String? _streamUid;
  int _retry = 0;
  bool _importing = false;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    InvitePass.instance.inviteRequests.addListener(_onInviteRequest);
    WeeklyLanding.instance.pending.addListener(_onWeeklyLanding);
  }

  @override
  void dispose() {
    InvitePass.instance.inviteRequests.removeListener(_onInviteRequest);
    WeeklyLanding.instance.pending.removeListener(_onWeeklyLanding);
    super.dispose();
  }

  /// 광고 잠금 화면에서 '친구 초대'를 눌렀다. 로그인 전이면 인연 탭 첫 화면이 곧 안내다.
  void _onInviteRequest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final uid = _streamUid;
      if (uid != null && _canAct(uid)) _openInvite(uid);
    });
  }

  /// 주간 리포트 알림으로 들어왔다. 목록을 받은 뒤 build에서 연다.
  void _onWeeklyLanding() {
    if (mounted && WeeklyLanding.instance.pending.value) setState(() {});
  }

  void _subscribe(String uid) {
    if (_streamUid == uid && _links != null && _contacts != null) return;
    _streamUid = uid;
    _links = ConnectionRepo.instance.watchLinks(uid).map((snapshot) {
      InvitePass.instance.observe(uid, snapshot.items).ignore();
      return snapshot;
    });
    _contacts = ContactRepo.instance.watch();
  }

  bool _canAct(String uid) {
    final session = ProfileSessionScope.of(context);
    return mounted &&
        session?.uid == uid &&
        session?.canUseSocial == true &&
        AuthService.instance.user?.uid == uid &&
        Prefs.instance.activeUid == uid;
  }

  void _toast(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _add() async {
    final uid = _streamUid;
    if (_adding || uid == null || !_canAct(uid)) return;
    _adding = true;
    try {
      final choice = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
            child: SingleChildScrollView(
                child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(tr('인연 추가'), style: Theme.of(sheet).textTheme.headlineSmall),
                const SizedBox(height: 12),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_add_alt_outlined),
                    title: Text(tr('지인 직접 등록')),
                    subtitle: Text(tr('상대방의 동의를 받고 정보를 입력해요.')),
                    onTap: () => Navigator.pop(sheet, 'contact')),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link_outlined),
                    title: Text(tr('초대코드로 연결')),
                    subtitle: Text(tr('앱을 사용하는 친구와 서로 연결해요.')),
                    onTap: () => Navigator.pop(sheet, 'invite')),
              ]),
        ))),
      );
      if (!mounted || !_canAct(uid)) return;
      if (choice == 'contact') {
        await _editContact(uid);
        return;
      }
      if (choice == 'invite') await _openInvite(uid);
    } finally {
      _adding = false;
    }
  }

  Future<void> _openInvite(String uid) async {
    if (!_canAct(uid)) return;
    final name = await InyeonTheme.push<String>(
        context, InviteScreen(profile: Prefs.instance.profile!));
    if (mounted &&
        _canAct(uid) &&
        name != null &&
        !InvitePass.instance.announcedFor(name)) {
      _toast(tr('{name}님과 연결됐어요.', {'name': name}));
    }
  }

  Future<void> _editContact(String uid, [ManualContact? contact]) async {
    if (!_canAct(uid)) return;
    final creationId =
        contact == null ? ContactRepo.instance.allocateCreateId(uid) : null;
    await showPersonInputSheet(
      context,
      expectedUid: uid,
      initial: contact?.profile,
      title: contact == null ? tr('지인 등록') : tr('지인 생일 확인'),
      onContactSave: (profile) async {
        if (!_canAct(uid)) throw StateError(tr('계정과 프로필을 다시 확인해 주세요.'));
        if (contact == null) {
          return ContactRepo.instance
              .add(profile, creationId: creationId!, expectedUid: uid);
        } else {
          return ContactRepo.instance.update(contact.id, profile,
              expectedBase: contact, expectedUid: uid);
        }
      },
    );
  }

  void _retryReads() => setState(() {
        _links = null;
        _contacts = null;
        _retry++;
      });

  Future<void> _editProfile() async {
    final uid = _streamUid;
    if (uid == null || !_canAct(uid)) return;
    final save = profileSaveFor(context);
    await InyeonTheme.push<void>(
        context,
        Builder(
            builder: (route) => OnboardingScreen(
                  initial: Prefs.instance.profile,
                  onSave: save,
                  onDone: () {
                    if (route.mounted &&
                        ModalRoute.of(route)?.isCurrent == true) {
                      Navigator.pop(route);
                    }
                  },
                )));
  }

  Future<void> _importPartners() async {
    final uid = _streamUid;
    if (_importing || uid == null || !_canAct(uid)) return;
    final partners = Prefs.instance.partners;
    if (partners.isEmpty || Prefs.instance.partnersImported) return;
    setState(() => _importing = true);
    try {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                title: Text(tr('궁합 상대를 가져올까요?')),
                content: Text(tr(
                    '이 계정에서 보던 {n}명의 정보를 비공개 지인으로 등록해요. 상대방의 동의를 받은 정보만 가져와 주세요.',
                    {'n': partners.length})),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: Text(tr('나중에'))),
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(tr('가져오기'))),
                ],
              ));
      if (!mounted || confirmed != true || !_canAct(uid)) return;
      await ContactRepo.instance.importPartners(partners, expectedUid: uid);
      if (!mounted || !_canAct(uid)) return;
      await Prefs.instance.markPartnersImported();
      if (mounted && _canAct(uid)) _toast(tr('궁합 상대를 가져왔어요.'));
    } catch (_) {
      if (mounted && _canAct(uid)) _toast(tr('가져오기를 완료하지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _detail(MapNode node, Profile profile, DateTime date) {
    final uid = _streamUid;
    if (uid == null || !_canAct(uid)) return;
    InyeonTheme.push<void>(
        context, RelationDetailScreen(me: profile, node: node, date: date));
  }

  void _weekly(List<NoticePerson> people, Profile profile, DateTime date,
      {String from = 'tab'}) {
    final uid = _streamUid;
    if (uid == null || !_canAct(uid)) return;
    InyeonTheme.push<void>(
        context,
        WeeklyReportScreen(
            profile: profile, date: date, people: people, from: from));
  }

  void _map(List<MapNode> nodes, Profile profile, DateTime date) {
    final uid = _streamUid;
    if (uid == null || !_canAct(uid)) return;
    InyeonTheme.push<void>(context, Builder(builder: (route) {
      final session = ProfileSessionScope.of(route);
      final allowed = session?.uid == uid &&
          session?.canUseSocial == true &&
          AuthService.instance.user?.uid == uid &&
          Prefs.instance.activeUid == uid;
      return Scaffold(
        appBar: AppBar(title: Text(tr('인연 지도'))),
        body: !allowed
            ? ProfileNotice(
                message: session?.error ?? tr('계정과 프로필을 다시 확인해 주세요.'),
                session: session)
            : InyeonMapView(
                centerLabel: profile.name,
                centerCard: SajuCard.of(profile),
                nodes: nodes,
                centerCaption:
                    tr('{m}월 {d}일 기준 · 방향은 중심 인물 기준이에요.',
                        {'m': date.month, 'd': date.day}),
                onTapNode: (node) {
                  if (!route.mounted ||
                      session?.uid != uid ||
                      session?.canUseSocial != true ||
                      AuthService.instance.user?.uid != uid ||
                      Prefs.instance.activeUid != uid) {
                    return;
                  }
                  InyeonTheme.push<void>(
                      route,
                      RelationDetailScreen(
                          me: profile, node: node, date: date));
                }),
      );
    }));
  }

  @override
  Widget build(BuildContext context) {
    final session = ProfileSessionScope.of(context);
    if (session?.uid != null &&
        (!session!.initialized || !session.canUseSocial)) {
      return _MessagePage(
              pose: MascotPose.chorongPoint,
          title: tr('프로필을 확인해 주세요'),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ProfileNotice(
                message: session.error ??
                    session.notice ??
                    tr('서버 프로필을 확인하면 인연을 이용할 수 있어요.'),
                session: session),
            if (contactOwnerIsCurrent(context, session.uid!))
              ContactPendingPanel(
                  key: ValueKey(session.uid), uid: session.uid!),
          ]));
    }
    if (!FirebaseBoot.ready) {
      return _MessagePage(
              pose: MascotPose.chorongSorry,
          title: tr('지금은 인연에 연결할 수 없어요'),
          child: Text(
              tr('서버 연결을 준비하지 못했어요. 앱을 다시 열어 주세요.\n오늘의 운세와 기록은 계속 이용할 수 있어요.')));
    }
    _auth ??= AuthService.instance.authState;
    return StreamBuilder<User?>(
      stream: _auth,
      initialData: AuthService.instance.user,
      builder: (context, auth) {
        if (auth.hasError) {
          return _MessagePage(
              pose: MascotPose.chorongSorry,
              title: tr('로그인 상태를 확인하지 못했어요'),
              child: Text(tr('앱을 다시 열어 로그인 상태를 확인해 주세요.')));
        }
        final user = auth.data;
        if (user == null) {
          return _MessagePage(
              pose: MascotPose.yeoniHeart,
              title: tr('함께 살펴볼 인연을 등록해 보세요'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr('로그인하면 지인을 직접 등록하거나 초대코드로 친구와 연결할 수 있어요.')),
                  ValueListenableBuilder<String?>(
                      valueListenable: InstallInvite.instance.pending,
                      builder: (context, invited, _) => invited == null
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.only(top: Sp.md),
                              child: Text(
                                  tr('받은 초대코드({code})가 있어요. 로그인하면 바로 연결할 수 있어요.',
                                      {'code': invited}),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(color: AppTheme.gold)),
                            )),
                  const SizedBox(height: 24),
                  FilledButton(
                      onPressed: () =>
                          InyeonTheme.push<bool>(context, const LoginScreen()),
                      child: Text(tr('로그인하고 인연 보기'))),
                  const SizedBox(height: 16),
                  Text(
                      tr('연결된 친구와 그 친구의 인연 지도에 이름과 사주 요약이 보여요. 생년월일 원본은 다른 이용자에게 공개되지 않아요.'),
                      style: Theme.of(context).textTheme.bodyMedium),
                ],
              ));
        }
        if (session == null ||
            !session.initialized ||
            session.uid != user.uid ||
            !session.canUseSocial ||
            Prefs.instance.activeUid != user.uid) {
          return _MessagePage(
              pose: MascotPose.chorongPoint,
              title: tr('프로필을 확인해 주세요'),
              child: ProfileNotice(
                  message: session?.error ??
                      session?.notice ??
                      tr('서버 프로필을 확인한 뒤 인연을 이용할 수 있어요.'),
                  session: session));
        }
        _subscribe(user.uid);
        final profile = Prefs.instance.profile!;
        final date = Today.instance.date;
        return SafeArea(
            bottom: false,
            child: Column(children: [
              ValueListenableBuilder<String?>(
                  valueListenable: InstallInvite.instance.pending,
                  builder: (context, invited, _) => invited == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(
                              Sp.page, Sp.sm, Sp.page, 0),
                          child: EntryTile(
                            key: const ValueKey('install-invite-card'),
                            leading: const EmojiBadge('💌'),
                            title: tr('받은 초대가 있어요'),
                            subtitle: tr('{code} 코드로 연결하면 둘의 궁합을 바로 볼 수 있어요',
                                {'code': invited}),
                            highlight: true,
                            accent: true,
                            onTap: () => _openInvite(user.uid),
                          ),
                        )),
              Expanded(
                  child: StreamBuilder<PeopleSnapshot<LinkPerson>>(
                key: ValueKey(('links', user.uid, _retry)),
                stream: _links,
                builder: (context, links) =>
                    StreamBuilder<PeopleSnapshot<ManualContact>>(
                  key: ValueKey(('contacts', user.uid, _retry)),
                  stream: _contacts,
                  builder: (context, contacts) {
                    if (links.hasError || contacts.hasError) {
                      return _MessagePage(
              pose: MascotPose.chorongSorry,
                          title: tr('인연을 불러오지 못했어요'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(tr(
                                  '네트워크와 로그인 상태를 확인해 주세요. 계정 삭제를 요청했다면 인연 이용이 제한돼요.')),
                              ContactPendingPanel(uid: user.uid),
                              const SizedBox(height: 16),
                              OutlinedButton(
                                  onPressed: _retryReads,
                                  child: Text(tr('다시 시도'))),
                            ],
                          ));
                    }
                    if (!links.hasData || !contacts.hasData) {
                      return SingleChildScrollView(
                          child: Column(children: [
                        ContactPendingPanel(uid: user.uid),
                        MascotLoading(text: tr('인연을 불러오는 중이에요.')),
                      ]));
                    }
                    final mine = SajuCard.of(profile);
                    final nodes = <MapNode>[
                      for (final person in links.data!.items)
                        MapNode(
                            id: person.uid,
                            name: person.name,
                            card: person.card,
                            link: person,
                            relation: dailyRelationOf(
                                me: mine,
                                other: person.card,
                                pairKey: connIdOf(user.uid, person.uid),
                                date: date)),
                      for (final contact in contacts.data!.items)
                        if (contact.profile.isValid)
                          MapNode(
                              id: 'contact:${contact.id}',
                              name: contact.profile.name,
                              card: SajuCard.of(contact.profile),
                              contact: contact,
                              isContact: true,
                              relation: dailyRelationOf(
                                  me: mine,
                                  other: SajuCard.of(contact.profile),
                                  pairKey: 'c|${contact.id}',
                                  date: date)),
                    ];
                    final people = noticePeopleOf(user.uid, nodes);
                    if (WeeklyLanding.instance.pending.value) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_canAct(user.uid) &&
                            WeeklyLanding.instance.take()) {
                          _weekly(people, profile, date, from: 'notice');
                        }
                      });
                    }
                    return _PeopleList(
                        key: ValueKey(user.uid),
                        profile: profile,
                        uid: user.uid,
                        nodes: nodes,
                        issues: [
                          ...links.data!.issues,
                          ...contacts.data!.issues
                        ],
                        fromCache:
                            links.data!.fromCache || contacts.data!.fromCache,
                        hasPendingWrites: links.data!.hasPendingWrites ||
                            contacts.data!.hasPendingWrites,
                        date: date,
                        importing: _importing,
                        onAdd: _add,
                        onEditProfile: _editProfile,
                        onImport: _importPartners,
                        onRetry: _retryReads,
                        onOpen: (node) => _detail(node, profile, date),
                        onMap: () => _map(nodes, profile, date),
                        onWeekly: () => _weekly(people, profile, date),
                        people: people);
                  },
                ),
              )),
              const BannerAdSlot(),
            ]));
      },
    );
  }
}

class _PeopleList extends StatefulWidget {
  const _PeopleList(
      {super.key,
      required this.profile,
      required this.uid,
      required this.nodes,
      required this.issues,
      required this.fromCache,
      required this.hasPendingWrites,
      required this.date,
      required this.onAdd,
      required this.onOpen,
      required this.onMap,
      required this.onRetry,
      required this.onEditProfile,
      required this.onImport,
      required this.onWeekly,
      required this.people,
      required this.importing});
  final Profile profile;
  final String uid;
  final List<MapNode> nodes;
  final List<PersonReadIssue> issues;
  final bool fromCache, hasPendingWrites;
  final DateTime date;
  final VoidCallback onAdd, onMap, onEditProfile, onImport, onRetry;
  final ValueChanged<MapNode> onOpen;
  final VoidCallback onWeekly;

  /// 주간 리포트 재료. [nodes]와 같은 사람들.
  final List<NoticePerson> people;
  final bool importing;
  @override
  State<_PeopleList> createState() => _PeopleListState();
}

class _PeopleListState extends State<_PeopleList> {
  final _search = TextEditingController();
  bool? _contact;
  bool _asMap = true;

  // 검색어를 칠 때마다 7일 x 2주치를 다시 계산하지 않게, 목록이 바뀔 때만 만든다.
  (List<NoticePerson>, DateTime, WeeklyReport)? _weekly;
  WeeklyReport get _report {
    final cached = _weekly;
    if (cached != null &&
        identical(cached.$1, widget.people) &&
        cached.$2 == widget.date) {
      return cached.$3;
    }
    final report = weeklyReportOf(
        me: widget.profile, people: widget.people, date: widget.date);
    _weekly = (widget.people, widget.date, report);
    return report;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _normalized(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'\s+'), '');

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final query = _normalized(_search.text);
    final sorted = [...widget.nodes]..sort((a, b) {
        final unnamed = (a.name.trim().isEmpty ? 1 : 0)
            .compareTo(b.name.trim().isEmpty ? 1 : 0);
        if (unnamed != 0) return unnamed;
        final name =
            _normalized(a.displayName).compareTo(_normalized(b.displayName));
        return name == 0 ? a.id.compareTo(b.id) : name;
      });
    final people = sorted
        .where((p) =>
            (_contact == null || p.isContact == _contact) &&
            _normalized(p.displayName).contains(query))
        .toList();
    final issues = widget.issues
        .where((p) =>
            (_contact == null ||
                (p.kind == PersonReadKind.contact) == _contact) &&
            _normalized(p.safeName).contains(query))
        .toList();
    final total = sorted.length + widget.issues.length;
    // 큰 글자·좁은 화면에서는 지도가 읽히지 않으니 목록만 보여준다.
    final mapFits = InyeonMapGraph.fits(
        context, math.min(600.0, MediaQuery.sizeOf(context).width) - 48);
    final canMap = mapFits && sorted.isNotEmpty;
    final asMap = _asMap && canMap;
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              key: const PageStorageKey('inyeon-directory-scroll'),
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              children: [
                Row(children: [
                  Expanded(child: Text(tr('인연'), style: t.headlineLarge)),
                  FilledButton.icon(
                      onPressed: widget.onAdd,
                      icon: const Icon(Icons.add, size: 19),
                      label: Text(tr('추가'))),
                ]),
                const SizedBox(height: 10),
                // 지도가 첫 화면에 다 보이도록 날짜 줄에 붙여 둔다.
                Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Sp.sm,
                    children: [
                Text(
                    tr('{m}월 {d}일 {weekday}', {
                      'm': widget.date.month,
                      'd': widget.date.day,
                      'weekday': [
                        tr('월요일'),
                        tr('화요일'),
                        tr('수요일'),
                        tr('목요일'),
                        tr('금요일'),
                        tr('토요일'),
                        tr('일요일'),
                      ][widget.date.weekday - 1],
                    }),
                    style: t.bodyMedium),
                      if (widget.people.isNotEmpty)
                        _WeeklyButton(
                            report: _report, onTap: widget.onWeekly),
                    ]),
                if (widget.profile.name.trim().isEmpty) ...[
                  const SizedBox(height: 16),
                  TextButton(
                      onPressed: widget.onEditProfile,
                      child: Text(tr('친구에게 보일 이름 설정'))),
                ],
                const SizedBox(height: 24),
                ContactPendingPanel(uid: widget.uid),
                if (widget.fromCache)
                  Text(tr('기기에 저장된 목록을 표시하고 있어요. 서버 확인 중이에요.')),
                if (widget.hasPendingWrites)
                  Text(tr('서버에서 확인되지 않은 변경이 있어요. 저장 완료를 뜻하지 않아요.')),
                if (widget.issues.isNotEmpty)
                  Text(tr('정보 확인이 필요한 인연 {n}명', {'n': widget.issues.length})),
                if (total > 0) ...[
                  TextField(
                      key: const ValueKey('inyeon-search'),
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: t.bodyLarge,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                          labelText: tr('이름 검색'),
                          prefixIcon: const Icon(Icons.search, size: 22),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: tr('검색어 지우기'),
                                  onPressed: () => setState(_search.clear),
                                  icon: const Icon(Icons.close)))),
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final choice in <(String, bool?)>[
                      (tr('전체 {n}', {'n': total}), null),
                      (tr('친구 연결'), false),
                      (tr('직접 등록'), true)
                    ])
                      ChoiceChip(
                          label: Text(choice.$1),
                          selected: _contact == choice.$2,
                          showCheckmark: false,
                          labelStyle: TextStyle(
                              fontSize: 14,
                              color: _contact == choice.$2
                                  ? colors.onPrimary
                                  : colors.onSurfaceVariant,
                              fontWeight: FontWeight.w600),
                          selectedColor: colors.primary,
                          backgroundColor: colors.surface,
                          side: BorderSide(
                              color: _contact == choice.$2
                                  ? colors.primary
                                  : colors.outlineVariant),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          onSelected: (_) =>
                              setState(() => _contact = choice.$2)),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: Text(tr('내 인연'), style: t.titleMedium)),
                    TextButton(
                        onPressed: sorted.isEmpty ? null : widget.onMap,
                        child: Text(tr('해설 보기')))
                  ]),
                  if (canMap) ...[
                    const SizedBox(height: Sp.sm),
                    Row(spacing: Sp.sm, children: [
                      for (final map in [true, false])
                        SegmentChip(
                            key: ValueKey(
                                'inyeon-view-${map ? 'map' : 'list'}'),
                            label: map ? tr('지도') : tr('목록'),
                            selected: _asMap == map,
                            idleColor: AppTheme.inkSoft,
                            onTap: () => setState(() => _asMap = map)),
                    ]),
                    const SizedBox(height: Sp.md),
                  ],
                  if (!asMap) const Divider(),
                ],
                if (asMap && people.isNotEmpty) ...[
                  InyeonMapGraph(
                      centerLabel: widget.profile.name,
                      centerCard: SajuCard.of(widget.profile),
                      nodes: people,
                      onTapNode: widget.onOpen),
                  const SizedBox(height: Sp.md),
                  Text(
                      tr('후광이 밝을수록 오늘 궁합이 좋아요. '
                          '얼굴을 누르면 자세히, 지도를 누르면 크게 볼 수 있어요.'),
                      style: t.bodySmall),
                ],
                if (!asMap)
                for (final person in people)
                  Semantics(
                      button: true,
                      child: InkWell(
                        key: ValueKey('person-${person.id}'),
                        onTap: () => widget.onOpen(person),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 19),
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ExcludeSemantics(
                                      child: CircleAvatar(
                                          radius: 22,
                                          backgroundColor:
                                              colors.surfaceContainer,
                                          foregroundColor: colors.primary,
                                          child: Text(
                                              person.name.trim().isEmpty
                                                  ? '?'
                                                  : person.displayName
                                                      .characters.first,
                                              style: const TextStyle(
                                                  fontSize: 17,
                                                  fontWeight:
                                                      FontWeight.w600)))),
                                  const SizedBox(width: 14),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(person.displayName,
                                            style: t.titleMedium),
                                        const SizedBox(height: 5),
                                        Text(
                                            person.relation.sector.readingTitle,
                                            style: t.bodyMedium),
                                        const SizedBox(height: 7),
                                        Text(
                                            tr('{kind} · 오늘 궁합 {n}점', {
                                              'kind': person.isContact
                                                  ? tr('직접 등록')
                                                  : tr('친구 연결'),
                                              'n': person.relation.score,
                                            }),
                                            style: t.labelMedium),
                                      ])),
                                  const SizedBox(width: 4),
                                  Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Icon(Icons.chevron_right,
                                          size: 20,
                                          color: colors.onSurfaceVariant)),
                                ])),
                      )),
                for (final issue in issues)
                  PersonReadIssueTile(
                      key: ValueKey((issue.kind, issue.id)),
                      uid: widget.uid,
                      issue: issue,
                      onRetry: widget.onRetry),
                if (total == 0) ...[
                  const SizedBox(height: 32),
                  const MascotImage(MascotPose.yeoniHeart, height: 112),
                  const SizedBox(height: Sp.lg),
                  Text(tr('첫 인연을 추가해 보세요'), style: t.headlineSmall),
                  const SizedBox(height: 12),
                  Text(tr('지인을 직접 등록하거나 초대코드로 친구와 연결할 수 있어요.'), style: t.bodyLarge),
                  const SizedBox(height: 24),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                          onPressed: widget.onAdd, child: Text(tr('인연 추가')))),
                ] else if (people.isEmpty && issues.isEmpty) ...[
                  const SizedBox(height: 32),
                  Text(tr('검색 결과가 없어요'), style: t.titleMedium),
                  const SizedBox(height: 12),
                  Text(tr('이름이나 선택한 분류를 확인해 주세요.'), style: t.bodyMedium),
                ],
                if (Prefs.instance.partners.isNotEmpty &&
                    !Prefs.instance.partnersImported) ...[
                  const SizedBox(height: 20),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                          onPressed: widget.importing ? null : widget.onImport,
                          child: Text(
                              widget.importing ? tr('가져오는 중') : tr('궁합 상대 가져오기')))),
                ],
                const SizedBox(height: 24),
                Text(tr('사주 규칙으로 만든 오락용 해석이에요.\n점수는 실제 관계의 가치나 확률을 뜻하지 않아요.'),
                    style: t.labelMedium),
              ],
            )));
  }
}

/// 인연 화면의 주간 리포트 입구. 이번 주 앞에 서는 사람 이름을 붙여 궁금하게 한다.
class _WeeklyButton extends StatelessWidget {
  const _WeeklyButton({required this.report, required this.onTap});
  final WeeklyReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final star = report.star;
    return Semantics(
      button: true,
      label: tr('이번 주 인연 리포트 보기'),
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('weekly-report-tile'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(Rad.pill),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.xs),
          decoration: BoxDecoration(
            color: AppTheme.gold.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(Rad.pill),
            border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(
                star != null
                    ? tr('📮 주간 리포트 · {name}', {'name': star.called})
                    : tr('📮 이번 주 인연 리포트'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: AppTheme.gold),
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: AppTheme.gold),
          ]),
        ),
      ),
    );
  }
}

/// 인연 화면과 같은 pairKey로 알림·리포트용 인연 목록을 만든다.
List<NoticePerson> noticePeopleOf(String uid, List<MapNode> nodes) => [
      for (final n in nodes)
        NoticePerson(
            name: n.name,
            card: n.card,
            pairKey: n.contact != null
                ? 'c|${n.contact!.id}'
                : connIdOf(uid, n.id)),
    ];

class _MessagePage extends StatelessWidget {
  const _MessagePage(
      {required this.pose, required this.title, required this.child});

  /// 안내는 초롱, 인연으로 이끄는 말은 연이.
  final MascotPose pose;
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => SafeArea(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                    alignment: Alignment.centerLeft,
                    child: MascotImage(pose, height: 112)),
                const SizedBox(height: Sp.lg),
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 16),
                child
              ],
            )),
      )));
}
