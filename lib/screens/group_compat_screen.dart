import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/daily_notice.dart';
import '../core/day_key.dart';
import '../core/firebase_boot.dart';
import '../core/lang.dart';
import '../core/notice_people.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/group_compat.dart';
import '../data/profile.dart';
import '../data/saju_card.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/share_card.dart';
import '../widgets/ui.dart';
import 'compat_screen.dart';
import '../widgets/share_frame.dart';

/// 모임 궁합. 단톡방에 한 장 올리면 거기 있는 사람 수만큼 궁금해진다.
///
/// 두 사람 궁합과 같은 계산을 모든 쌍에 돌리고, 순위보다 '수상'을 앞에 둔다
/// (최고의 짝꿍·분위기 메이커·티격태격 콤비) — 대화방에서 말이 붙는 건 그쪽이다.
class GroupCompatScreen extends StatefulWidget {
  const GroupCompatScreen({
    super.key,
    required this.profile,
    required this.date,
    this.loadInyeon,
  });

  final Profile profile;
  final DateTime date;

  /// 테스트용. 없으면 로그인돼 있을 때 인연 목록을 서버에서 읽는다.
  final Future<List<NoticePerson>> Function()? loadInyeon;

  @override
  State<GroupCompatScreen> createState() => _GroupCompatScreenState();
}

class _GroupCompatScreenState extends State<GroupCompatScreen> {
  late final GroupMember _me = GroupMember(
    id: 'me',
    name: widget.profile.name.trim().isEmpty
        ? tr('나')
        : widget.profile.name.trim(),
    card: SajuCard.of(widget.profile),
    source: GroupSource.me,
  );

  final _added = <GroupMember>[];
  List<GroupMember> _inyeon = const [];
  bool _loadingInyeon = false;
  final _selected = <String>{};
  GroupCompat? _result;

  late List<GroupMember> _candidates = _merge();

  @override
  void initState() {
    super.initState();
    _loadInyeon();
  }

  List<GroupMember> _merge() {
    final recent = [
      for (final (i, p) in Prefs.instance.partners.indexed)
        if (p.isValid && !p.birthTimeNeedsReview)
          GroupMember(
            id: 'recent|$i',
            name: p.name,
            card: SajuCard.of(p),
            source: GroupSource.recent,
          ),
    ];
    final merged = mergeGroupCandidates([
      _me,
      ..._added,
      ...recent,
      ..._inyeon,
    ]);
    return merged.where((m) => m.source != GroupSource.me).toList();
  }

  Future<void> _loadInyeon() async {
    final prefs = Prefs.instance;
    final uid = prefs.activeUid;
    var loader = widget.loadInyeon;
    if (loader == null) {
      if (uid == null || !FirebaseBoot.ready) return;
      if (AuthService.instance.user?.uid != uid) return;
      loader = () => fetchNoticePeople(uid);
    }
    // initState에서 동기로 불리므로 setState 없이 첫 빌드에 반영된다.
    _loadingInyeon = true;
    List<NoticePerson> people;
    try {
      people = await loader().timeout(const Duration(seconds: 15));
    } catch (_) {
      // 인연을 못 불러와도 최근 상대와 직접 추가로 충분히 쓸 수 있다.
      people = const [];
    }
    if (!mounted) return;
    if (!identical(prefs, Prefs.instance) || prefs.activeUid != uid) {
      setState(() => _loadingInyeon = false);
      return;
    }
    setState(() {
      _loadingInyeon = false;
      _inyeon = [
        for (final p in people)
          GroupMember(
            id: 'inyeon|${p.pairKey}',
            name: p.name,
            card: p.card,
            source: GroupSource.inyeon,
          ),
      ];
      _candidates = _merge();
      _selected.retainWhere((id) => _candidates.any((c) => c.id == id));
    });
  }

  void _toggle(GroupMember m) {
    if (_selected.contains(m.id)) {
      setState(() => _selected.remove(m.id));
      return;
    }
    if (_selected.length >= groupMaxOthers) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('나를 빼고 최대 {n}명까지 고를 수 있어요.',
              {'n': groupMaxOthers})),
        ),
      );
      return;
    }
    setState(() => _selected.add(m.id));
  }

  Future<void> _add() async {
    await showModalBottomSheet<Profile>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PartnerSheet(
        submitLabel: tr('추가하기'),
        onSave: (p) async {
          await Prefs.instance.rememberPartner(p);
          if (!mounted) return;
          final member = GroupMember(
            id: 'added|${_added.length}',
            name: p.name,
            card: SajuCard.of(p),
            source: GroupSource.recent,
          );
          setState(() {
            // 직접 추가한 줄이 최근 상대의 같은 사람보다 앞서므로 그 줄이 남는다.
            _added.insert(0, member);
            _candidates = _merge();
            _selected.retainWhere((id) => _candidates.any((c) => c.id == id));
            if (_selected.length < groupMaxOthers &&
                _candidates.any((c) => c.id == member.id)) {
              _selected.add(member.id);
            }
          });
        },
      ),
    );
  }

  void _run() {
    final chosen = [
      _me,
      for (final c in _candidates)
        if (_selected.contains(c.id)) c,
    ];
    if (chosen.length < groupMinOthers + 1) return;
    Analytics.log('group_compat_view');
    setState(() => _result = groupCompatOf(chosen, date: widget.date));
  }

  Future<void> _share(GroupCompat g) => showSharePreview(
    context,
    card: GroupShareCard(group: g),
    fileName: 'neowana_group_${dayKey(g.date)}',
    text: groupShareText(g),
    type: 'group',
  );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('모임 궁합')),
        actions: [
          if (r != null)
            IconButton(
              tooltip: tr('다시 고르기'),
              icon: const Icon(Icons.group_add_outlined),
              onPressed: () => setState(() => _result = null),
            ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(child: r == null ? _buildPicker() : _buildResult(r)),
            const BannerAdSlot(),
          ],
        ),
      ),
    );
  }

  Widget _buildPicker() {
    final t = Theme.of(context).textTheme;
    final ready = _selected.length >= groupMinOthers;
    return ListView(
      key: const PageStorageKey('group_picker'),
      padding: Sp.pageInsets,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('우리 모임은 누가 누구랑 잘 맞을까'), style: t.titleMedium),
              const SizedBox(height: Sp.md),
              Text(
                tr('나를 포함해 3~6명의 오늘 궁합을 한 번에 계산해요. '
                    '최고의 짝꿍, 분위기 메이커, 티격태격 콤비를 뽑아 드려요.'),
                style: t.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.section),
        SectionHeader(
          tr('함께 볼 사람'),
          subtitle: tr('{n}명 이상 골라 주세요', {'n': groupMinOthers}),
          trailing: Text(
            '${_selected.length}/$groupMaxOthers',
            style: t.labelLarge?.copyWith(
              color: ready ? AppTheme.gold : AppTheme.textDim,
            ),
          ),
        ),
        EntryTile(
          leading: const EmojiBadge('🙂'),
          title: _me.name,
          subtitle: tr('나 · {animal}띠', {'animal': _me.card.animal}),
          accent: true,
          trailing: const Icon(
            Icons.check_circle_rounded,
            color: AppTheme.gold,
            size: 24,
          ),
        ),
        for (final c in _candidates) ...[
          const SizedBox(height: Sp.sm),
          _CandidateRow(
            member: c,
            selected: _selected.contains(c.id),
            onTap: () => _toggle(c),
          ),
        ],
        if (_loadingInyeon) ...[
          const SizedBox(height: Sp.md),
          Footnote(tr('인연 목록을 불러오는 중이에요…'), center: true),
        ],
        const SizedBox(height: Sp.xl),
        OutlinedButton.icon(
          onPressed: _add,
          icon: const Icon(
            Icons.person_add_alt_rounded,
            size: 20,
            color: AppTheme.gold,
          ),
          label: Text(tr('사람 추가하기'),
              style: const TextStyle(color: AppTheme.gold)),
        ),
        const SizedBox(height: Sp.md),
        FilledButton.icon(
          onPressed: ready ? _run : null,
          icon: const Icon(Icons.groups_rounded, size: 20),
          label: Text(
            ready
                ? tr('{n}명 궁합표 보기', {'n': _selected.length + 1})
                : tr('{n}명 이상 골라 주세요', {'n': groupMinOthers}),
          ),
        ),
        const SizedBox(height: Sp.lg),
        Footnote(
          tr('직접 추가한 사람은 궁합 보기의 최근 상대 목록(최대 5명)에 함께 저장돼요. '
              '인연은 서버의 내 인연 목록을 읽기만 하고 바꾸지 않아요.'),
          center: true,
        ),
      ],
    );
  }

  Widget _buildResult(GroupCompat g) {
    final t = Theme.of(context).textTheme;
    final rival = g.rival;
    // 고르던 목록의 스크롤 위치를 물려받지 않고 표 머리부터 보여준다.
    return ListView(
      key: const ValueKey('group_result'),
      padding: Sp.pageInsets,
      children: [
        AppCard(
          gradient: true,
          padding: const EdgeInsets.all(Sp.xxl),
          child: Column(
            children: [
              Text(
                tr('{m}월 {d}일 · {members}명 · {pairs}쌍', {
                  'm': g.date.month,
                  'd': g.date.day,
                  'members': g.members.length,
                  'pairs': g.pairs.length,
                }),
                style: t.labelMedium,
              ),
              const SizedBox(height: Sp.sm),
              Text(tr('우리 모임 궁합표'), style: t.headlineSmall),
              const SizedBox(height: Sp.md),
              Text(
                g.members.map((m) => m.name).join(' · '),
                textAlign: TextAlign.center,
                style: t.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.md),
        FilledButton.icon(
          onPressed: () => _share(g),
          icon: const Icon(Icons.ios_share_rounded, size: 20),
          label: Text(tr('궁합표 이미지로 공유')),
        ),
        const SizedBox(height: Sp.section),
        SectionHeader(tr('오늘의 수상')),
        _AwardTile(
          emoji: '💞',
          title: tr('최고의 짝꿍'),
          names: g.best.names,
          score: g.best.score,
        ),
        const SizedBox(height: Sp.sm),
        _AwardTile(
          emoji: '🎉',
          title: tr('분위기 메이커'),
          names: tr('{name} · 모두와의 평균', {'name': g.maker.name}),
          score: g.makerAverage,
        ),
        if (rival != null) ...[
          const SizedBox(height: Sp.sm),
          _AwardTile(
            emoji: '⚡',
            title: tr('티격태격 콤비'),
            names: rival.names,
            score: rival.score,
          ),
        ],
        const SizedBox(height: Sp.section),
        SectionHeader(tr('모든 조합'),
            subtitle: tr('{n}쌍을 점수 순으로', {'n': g.pairs.length})),
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: Sp.lg,
            vertical: Sp.xs,
          ),
          child: Column(
            children: [
              for (var i = 0; i < g.pairs.length; i++) ...[
                _PairRow(rank: i + 1, pair: g.pairs[i]),
                if (i < g.pairs.length - 1) const Divider(),
              ],
            ],
          ),
        ),
        const SizedBox(height: Sp.md),
        Footnote(
          tr('두 사람씩 궁합 보기와 같은 방식(일간 오행·띠 관계·오행 보완·오늘 일진)으로 '
              '계산해요. 분위기 메이커는 다른 사람들과의 평균 점수가 가장 높은 사람이에요. '
              '결과는 오락용 콘텐츠이며 실제 관계를 예측하지 않아요.'),
        ),
      ],
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({
    required this.member,
    required this.selected,
    required this.onTap,
  });

  final GroupMember member;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final from =
        member.source == GroupSource.inyeon ? tr('내 인연') : tr('최근 궁합 상대');
    return Semantics(
      selected: selected,
      child: EntryTile(
        leading: EmojiBadge(member.source == GroupSource.inyeon ? '🤝' : '💞'),
        title: member.name,
        subtitle: tr('{from} · {animal}띠',
            {'from': from, 'animal': member.card.animal}),
        onTap: onTap,
        trailing: Icon(
          selected
              ? Icons.check_circle_rounded
              : Icons.radio_button_unchecked_rounded,
          color: selected ? AppTheme.gold : AppTheme.textDim,
          size: 24,
        ),
      ),
    );
  }
}

class _AwardTile extends StatelessWidget {
  const _AwardTile({
    required this.emoji,
    required this.title,
    required this.names,
    required this.score,
  });

  final String emoji;
  final String title;
  final String names;
  final int score;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return EntryTile(
      leading: EmojiBadge(emoji),
      title: title,
      subtitle: names,
      subtitleMaxLines: 1,
      trailing: Text(
        tr('{score}점', {'score': score}),
        style: t.titleMedium?.copyWith(color: AppTheme.tierColor(score)),
      ),
    );
  }
}

class _PairRow extends StatelessWidget {
  const _PairRow({required this.rank, required this.pair, this.dense = false});

  final int rank;
  final GroupPair pair;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(pair.score);
    final nameStyle = dense
        ? t.labelMedium?.copyWith(color: AppTheme.text)
        : t.titleSmall;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 6 : Sp.md),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '$rank',
              textAlign: TextAlign.center,
              style: (dense ? t.labelMedium : t.titleSmall)?.copyWith(
                color: rank <= 3 ? AppTheme.gold : AppTheme.textDim,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Text(
              pair.names,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nameStyle,
            ),
          ),
          const SizedBox(width: Sp.sm),
          Text(
            compatTierLabel(pair.compat.tier),
            style: t.labelSmall?.copyWith(color: color),
          ),
          const SizedBox(width: Sp.sm),
          SizedBox(
            width: 28,
            child: Text(
              '${pair.score}',
              textAlign: TextAlign.end,
              style: (dense ? t.labelLarge : t.titleMedium)?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 공유 이미지. 수상 셋과 전체 조합을 한 장에 담는다.
class GroupShareCard extends StatelessWidget {
  const GroupShareCard({super.key, required this.group});

  final GroupCompat group;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final g = group;
    final rival = g.rival;
    final d = g.date;
    return ShareCardFrame(
      theme: ShareTheme.group,
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xxl, Sp.lg, Sp.xl),
      child: Column(
        children: [
          Text(tr('{y}년 {m}월 {d}일', {'y': d.year, 'm': d.month, 'd': d.day}),
              style: t.labelMedium),
          const SizedBox(height: Sp.sm),
          Text(tr('우리 모임 궁합표'), style: t.titleMedium),
          const SizedBox(height: Sp.xs),
          Text(
            tr('{members}명 · {pairs}쌍',
                {'members': g.members.length, 'pairs': g.pairs.length}),
            style: t.labelSmall,
          ),
          const SizedBox(height: Sp.xl),
          _ShareAward(
            emoji: '💞',
            title: tr('최고의 짝꿍'),
            names: g.best.names,
            score: g.best.score,
          ),
          const SizedBox(height: Sp.sm),
          _ShareAward(
            emoji: '🎉',
            title: tr('분위기 메이커'),
            names: tr('{name} (평균)', {'name': g.maker.name}),
            score: g.makerAverage,
          ),
          if (rival != null) ...[
            const SizedBox(height: Sp.sm),
            _ShareAward(
              emoji: '⚡',
              title: tr('티격태격 콤비'),
              names: rival.names,
              score: rival.score,
            ),
          ],
          const SizedBox(height: Sp.lg),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
            decoration: BoxDecoration(
              color: AppTheme.ink.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(Rad.inner),
            ),
            child: Column(
              children: [
                for (var i = 0; i < g.pairs.length; i++)
                  _PairRow(rank: i + 1, pair: g.pairs[i], dense: true),
              ],
            ),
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

class _ShareAward extends StatelessWidget {
  const _ShareAward({
    required this.emoji,
    required this.title,
    required this.names,
    required this.score,
  });

  final String emoji;
  final String title;
  final String names;
  final int score;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.md),
      decoration: BoxDecoration(
        color: AppTheme.inkLift.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(Rad.inner),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.labelMedium?.copyWith(color: AppTheme.gold),
                ),
                const SizedBox(height: 2),
                Text(
                  names,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: Sp.sm),
          Text(
            tr('{score}점', {'score': score}),
            style: t.titleSmall?.copyWith(
              color: AppTheme.tierColor(score),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
