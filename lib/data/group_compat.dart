import '../core/install_invite.dart';
import '../core/lang.dart';
import 'compatibility.dart';
import 'saju_card.dart';

/// 나를 빼고 고를 수 있는 사람 수. 6명이면 15쌍이라 한 화면·한 이미지에 들어간다.
const groupMaxOthers = 5;
const groupMinOthers = 2;

enum GroupSource { me, recent, inyeon }

class GroupMember {
  const GroupMember({
    required this.id,
    required this.name,
    required this.card,
    required this.source,
  });

  final String id;
  final String name;
  final SajuCard card;
  final GroupSource source;

  /// 최근 상대와 인연에 같은 사람이 둘 다 있으면 한 번만 보여준다.
  String get dedupeKey =>
      '${name.trim()}|${card.gan.index}|'
      '${card.yearZhi.index}|${card.elementCounts.join(',')}';

  GroupMember named(String label) =>
      GroupMember(id: id, name: label, card: card, source: source);
}

/// 앞에 온 쪽을 남기고 겹치는 사람을 뺀 뒤, 이름 없는 사람에게 '친구 N'을 붙인다.
List<GroupMember> mergeGroupCandidates(Iterable<GroupMember> people) {
  final seen = <String>{};
  final out = <GroupMember>[];
  var unnamed = 0;
  for (final p in people) {
    if (!seen.add(p.dedupeKey)) continue;
    final name = p.name.trim();
    out.add(name.isEmpty ? p.named(tr('친구 {n}', {'n': ++unnamed})) : p.named(name));
  }
  return out;
}

class GroupPair {
  const GroupPair(this.a, this.b, this.compat);

  final GroupMember a;
  final GroupMember b;
  final CompatScore compat;

  int get score => compat.score;
  String get names => '${a.name} · ${b.name}';
}

class GroupCompat {
  const GroupCompat({
    required this.date,
    required this.members,
    required this.pairs,
    required this.maker,
    required this.makerAverage,
  });

  final DateTime date;
  final List<GroupMember> members;

  /// 점수 높은 순. 같은 점수는 고른 순서대로.
  final List<GroupPair> pairs;

  /// 다른 사람들과의 평균 궁합이 가장 높은 사람.
  final GroupMember maker;
  final int makerAverage;

  GroupPair get best => pairs.first;

  /// 모두 같은 점수면 '티격태격'이 어색하므로 뺀다.
  GroupPair? get rival =>
      pairs.last.score < pairs.first.score ? pairs.last : null;
}

GroupCompat groupCompatOf(List<GroupMember> members, {required DateTime date}) {
  if (members.length < groupMinOthers + 1) {
    throw ArgumentError.value(members.length, 'members', '3명 이상');
  }
  final indexed = <(int, int, GroupPair)>[];
  final totals = List.filled(members.length, 0);
  for (var i = 0; i < members.length; i++) {
    for (var j = i + 1; j < members.length; j++) {
      final compat = compatScoreOf(
        mine: members[i].card,
        theirs: members[j].card,
        date: date,
      );
      totals[i] += compat.score;
      totals[j] += compat.score;
      indexed.add((i, j, GroupPair(members[i], members[j], compat)));
    }
  }
  indexed.sort((x, y) {
    final byScore = y.$3.score.compareTo(x.$3.score);
    if (byScore != 0) return byScore;
    final byA = x.$1.compareTo(y.$1);
    return byA != 0 ? byA : x.$2.compareTo(y.$2);
  });

  var maker = 0;
  for (var i = 1; i < members.length; i++) {
    if (totals[i] > totals[maker]) maker = i;
  }
  return GroupCompat(
    date: date,
    members: List.unmodifiable(members),
    pairs: List.unmodifiable([for (final e in indexed) e.$3]),
    maker: members[maker],
    makerAverage: (totals[maker] / (members.length - 1)).round(),
  );
}

String groupShareText(GroupCompat g) => tr(
  '우리 모임 궁합표 — 최고의 짝꿍은 {names} ({score}점)\n'
  '우리 모임도 궁합 보러 가기 {link}',
  {
    'names': g.best.names,
    'score': g.best.score,
    'link': InstallInvite.storeLink(source: 'group_share'),
  },
);
