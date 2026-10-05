/// 사주 요약 카드.
///
/// 궁합 점수 계산에는 일간·년지·오행 분포만 필요하고 생년월일 자체는 쓰이지
/// 않는다(문장 시드에만 쓰였고, 그 자리는 uid 쌍으로 대체한다). 그래서 서버에
/// 연결 문서를 만들 때 생년월일 대신 이 요약만 비정규화한다 — 친구의 친구에게
/// 생년월일이 노출되는 일을 구조적으로 막기 위해서다. 필드를 늘릴 때는
/// "이 값이 남에게 보여도 되는가"를 먼저 물어야 한다.
library;

import '../core/lang.dart';
import 'profile.dart';
import 'saju.dart';

class SajuCard {
  const SajuCard({
    required this.name,
    required this.gan,
    required this.yearZhi,
    required this.elementCounts,
  });

  final String name;

  /// 일간 — 명리에서 '나 자신'.
  final Gan gan;

  /// 년지 — 띠 관계(삼합·육합·충·원진) 판정에 쓴다.
  final Zhi yearZhi;

  /// 오행 분포(목화토금수 순). 시주를 모르는 사람은 합이 6, 알면 8이다.
  final List<int> elementCounts;

  String get animal => yearZhi.animal;

  OhaengBalance get elements => OhaengBalance({
        for (var i = 0; i < Ohaeng.values.length; i++)
          Ohaeng.values[i]: elementCounts[i],
      });

  static SajuCard of(Profile profile) =>
      SajuCard.ofChart(SajuChart.of(profile), name: profile.name);

  static SajuCard ofChart(SajuChart chart, {required String name}) {
    final balance = chart.elements;
    return SajuCard(
      name: name,
      gan: chart.self,
      yearZhi: chart.year.zhi,
      elementCounts: [for (final e in Ohaeng.values) balance[e]],
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'gan': gan.index,
        'yearZhi': yearZhi.index,
        'elements': elementCounts,
      };

  static SajuCard fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final gan = json['gan'];
    final year = json['yearZhi'];
    final elements = json['elements'];
    if (name is! String ||
        name.runes.length > 12 ||
        gan is! int ||
        gan < 0 ||
        gan >= Gan.values.length ||
        year is! int ||
        year < 0 ||
        year >= Zhi.values.length ||
        elements is! List ||
        elements.length != 5 ||
        elements.any((e) => e is! int || e < 0 || e > 8)) {
      throw FormatException(tr('사주 요약 정보를 확인할 수 없어요.'));
    }
    final counts = elements.cast<int>();
    final total = counts.fold(0, (sum, count) => sum + count);
    if (total != 6 && total != 8) {
      throw FormatException(tr('사주 요약의 오행 분포를 확인할 수 없어요.'));
    }
    return SajuCard(
        name: name,
        gan: Gan.values[gan],
        yearZhi: Zhi.values[year],
        elementCounts: List<int>.unmodifiable(counts));
  }
}
