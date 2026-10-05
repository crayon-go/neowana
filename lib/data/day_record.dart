import '../core/day_key.dart';
import '../core/lang.dart';

/// 어제 운세가 맞았는지에 대한 사용자의 답.
///
/// 3단계로 둔 이유: 맞았다/틀렸다 둘만 두면 대부분이 답을 고르지 못하고
/// 그냥 지나간다. 운세는 애초에 딱 맞거나 딱 틀리는 종류의 글이 아니다.
enum Hit {
  yes('맞았어요', 1.0),
  so('비슷했어요', 0.5),
  no('아니에요', 0.0);

  const Hit(this.koLabel, this.weight);

  /// 한국어 원문 이름. 저장은 [name]으로 한다.
  final String koLabel;

  /// 화면에 보이는 이름(지금 언어).
  String get label => switch (this) {
    Hit.yes => tr('맞았어요'),
    Hit.so => tr('비슷했어요'),
    Hit.no => tr('아니에요'),
  };

  /// 적중률 계산에서 이 답이 갖는 값.
  final double weight;

  static Hit? byName(String? name) {
    for (final h in values) {
      if (h.name == name) return h;
    }
    return null;
  }
}

/// 하루치 사용자 기록. **사용자가 직접 남긴 것만** 담는다.
///
/// 운세 본문은 저장하지 않는다. 프로필이나 알고리즘이 바뀔 수 있으므로
/// 재생성한 본문을 당시 기록인 것처럼 표시하지 않는다.
class DayRecord {
  const DayRecord({
    required this.key,
    this.hit,
    this.diary,
    this.total,
    this.missions = const {},
  });

  /// `dayKey()` 형식의 날짜
  final String key;

  final Hit? hit;
  final String? diary;

  /// 그날 총운 점수 스냅샷.
  ///
  /// 재생성할 수 있는데도 저장하는 이유가 둘 있다. 사용자가 나중에
  /// 생년월일을 고치면 과거 점수가 전부 달라져 기록이 어긋나고, 목록에
  /// 그래프를 그릴 때 365일치 운세를 다시 만들지 않아도 된다.
  final int? total;

  /// 상세 운세에서 해낸 작은 미션의 번호(0부터). 미션 문장은 저장하지 않는다 —
  /// 본문과 같은 이유로, 다시 만든 문장을 당시 미션인 것처럼 보이지 않게.
  final Set<int> missions;

  DateTime? get date {
    if (!RegExp(r'^[0-9]{8}$').hasMatch(key)) return null;
    final parsed = parseDayKey(key);
    return parsed != null && dayKey(parsed) == key ? parsed : null;
  }

  bool get isEmpty =>
      hit == null && (diary == null || diary!.isEmpty) && missions.isEmpty;

  DayRecord copyWith({
    Hit? hit,
    String? diary,
    int? total,
    Set<int>? missions,
  }) => DayRecord(
        key: key,
        hit: hit ?? this.hit,
        diary: diary ?? this.diary,
        total: total ?? this.total,
        missions: missions ?? this.missions,
      );

  /// 한 날의 미션 수. 저장값 검증에도 쓴다.
  static const missionCount = 3;

  /// 날짜는 저장 맵의 키이므로 값에 중복해 넣지 않는다.
  Map<String, dynamic> toJson() => {
        if (hit != null) 'h': hit!.name,
        if (diary != null && diary!.isNotEmpty) 'd': diary,
        if (total != null) 't': total,
        if (missions.isNotEmpty) 'm': (missions.toList()..sort()),
      };

  factory DayRecord.fromJson(String key, Map<String, dynamic> json) {
    final hit = json['h'];
    final diary = json['d'];
    final total = json['t'];
    final missions = json['m'];
    if (DayRecord(key: key).date == null ||
        (hit != null && (hit is! String || Hit.byName(hit) == null)) ||
        (diary != null && diary is! String) ||
        (total != null && (total is! int || total < 0 || total > 100)) ||
        (missions != null &&
            (missions is! List ||
                missions.any(
                  (m) => m is! int || m < 0 || m >= missionCount,
                )))) {
      throw const FormatException('Invalid record');
    }
    return DayRecord(
      key: key,
      hit: Hit.byName(hit as String?),
      diary: diary as String?,
      total: total as int?,
      missions: {...?(missions as List?)?.cast<int>()},
    );
  }
}
