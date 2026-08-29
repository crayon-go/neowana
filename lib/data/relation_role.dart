/// 인연 지도의 방향(섹터)과 오늘의 역할.
///
/// 지도의 핵심 규칙 두 가지:
///
/// 1. **섹터는 원국 기반이라 불변이다.** 내 일간 오행과 상대 일간 오행의
///    방향 관계(누가 누구를 생·극하는가)로 정해진다. 날마다 사람이 다른
///    방향으로 튀면 지도를 읽을 수 없으므로, 매일 바뀌는 것은 역할 라벨과
///    중심으로부터의 거리(점수)뿐이다.
/// 2. **섹터는 의도적으로 비대칭이다.** A의 지도에서 B가 '나를 돕는 인연'이면
///    B의 지도에서 A는 '내가 돕는 인연'이다. 궁합 점수가 대칭인 것과 다른
///    층위 — 관계의 성질은 같아도 방향은 서로 반대에서 본다.
library;

import '../core/day_key.dart';
import '../core/seed.dart';
import 'compatibility.dart';
import 'content/compat_text.dart';
import 'content/relation_text.dart';
import 'saju.dart';
import 'saju_card.dart';

/// 지도 위의 방향. 선언 순서가 곧 시계 방향 배치 순서다(12시부터).
enum RelationSector {
  /// 상대가 나를 생(生) — 도움을 받는 방향. 귀인 자리.
  benefactor,

  /// 내가 상대를 생 — 도움을 주는 방향.
  nurture,

  /// 비견(같은 오행) — 나란히 가는 방향.
  peer,

  /// 내가 상대를 극(剋) — 내가 주도하는 방향.
  drive,

  /// 상대가 나를 극 — 긴장과 단련의 방향.
  challenge;

  /// [mine]이 본 [theirs]의 방향. 반대에서 보면 benefactor↔nurture,
  /// drive↔challenge가 서로 뒤집히고 peer만 대칭이다.
  static RelationSector of(Ohaeng mine, Ohaeng theirs) {
    if (mine == theirs) return RelationSector.peer;
    if (generates(theirs, mine)) return RelationSector.benefactor;
    if (generates(mine, theirs)) return RelationSector.nurture;
    if (controls(mine, theirs)) return RelationSector.drive;
    return RelationSector.challenge;
  }

  String get title => sectorTitle[this]!;
}

/// 오늘의 일진 오행이 상대의 일간 오행에 어떻게 작용하는가.
/// 다섯 오행 사이에는 이 다섯 관계밖에 없으므로 빠지는 조합이 없다.
enum DayAspect {
  /// 일진이 상대를 생 — 상대가 기운을 받는 날.
  boosts,

  /// 일진과 상대가 같은 오행.
  matches,

  /// 일진이 상대를 극 — 상대가 눌리는 날.
  presses,

  /// 상대가 일진을 생 — 상대가 기운을 내어주는 날.
  drains,

  /// 상대가 일진을 극.
  defies;

  static DayAspect of(Ohaeng day, Ohaeng theirs) {
    if (day == theirs) return DayAspect.matches;
    if (generates(day, theirs)) return DayAspect.boosts;
    if (controls(day, theirs)) return DayAspect.presses;
    if (generates(theirs, day)) return DayAspect.drains;
    return DayAspect.defies;
  }
}

/// 하루치 관계. (두 카드, pairKey, 날짜)가 같으면 항상 같은 결과가 나온다.
class DailyRelation {
  const DailyRelation({
    required this.sector,
    required this.aspect,
    required this.caution,
    required this.roleLabel,
    required this.line,
    required this.compat,
  });

  final RelationSector sector;
  final DayAspect aspect;

  /// 띠가 충·원진 — 좋은 섹터라도 오늘의 문장 톤을 낮춘다.
  final bool caution;

  /// 오늘의 역할. 예: '나를 돕는 귀인'.
  final String roleLabel;

  /// 지도·상세 상단의 한 줄.
  final String line;

  final CompatScore compat;

  int get score => compat.score;
}

/// [pairKey]는 관계의 정체성 — 회원 연결은 정렬한 uid 쌍, 수동 연락처는
/// 정렬한 생일 dayKey 쌍을 쓴다. 문장 시드에만 들어가므로 형식이 섞여도
/// 충돌만 나지 않으면 된다.
DailyRelation dailyRelationOf({
  required SajuCard me,
  required SajuCard other,
  required String pairKey,
  required DateTime date,
}) {
  final compat = compatScoreOf(mine: me, theirs: other, date: date);
  final sector = RelationSector.of(me.gan.ohaeng, other.gan.ohaeng);
  final aspect = DayAspect.of(compat.dayOhaeng, other.gan.ohaeng);
  final caution =
      compat.zhiBond == ZhiBond.chung || compat.zhiBond == ZhiBond.wonjin;

  final rng = Seed.keyedRng('role|$pairKey|${dayKey(date)}');
  return DailyRelation(
    sector: sector,
    aspect: aspect,
    caution: caution,
    roleLabel: caution ? cautionRoleLabel[sector]! : roleLabel[sector]![aspect]!,
    line: rng.pick(caution ? cautionLinePool : roleLinePool[sector]!),
    compat: compat,
  );
}

/// 회원 연결용 심층 해설. 생년월일 없이 카드만으로 만든다.
/// (수동 연락처는 생일을 아니까 기존 [compatibilityOf]를 그대로 쓴다.)
List<String> relationDeepLinesOf(SajuCard me, SajuCard other) {
  final bond = OhaengBond.of(me.gan.ohaeng, other.gan.ohaeng);
  final zhiBond = ZhiBond.of(me.yearZhi, other.yearZhi);
  return [
    ohaengNarrativeOf(me.gan, other.gan, bond),
    zhiBondText[zhiBond]!,
    if (complementCountOf(me.elements, other.elements) > 0)
      complementNarrativeOf(me.elements, other.elements)
    else
      noComplementText,
  ];
}
