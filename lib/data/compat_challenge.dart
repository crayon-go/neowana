import 'dart:math' as math;

import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/seed.dart';
import 'compatibility.dart';
import 'content/compat_text.dart';
import 'profile.dart';
import 'saju_card.dart';

/// 궁합 도전장. 받은 사람이 생일만 넣으면 보낸 사람과의 궁합이 바로 나온다.
///
/// 링크에는 인연 지도에서 친구에게 보이는 것과 같은 사주 요약(이름·일간·띠·오행
/// 분포)만 싣는다. 생년월일은 싣지 않는다 — [SajuCard]가 그 경계다.
class CompatChallenge {
  const CompatChallenge({required this.card, this.invite});

  final SajuCard card;

  /// 보낸 사람의 초대코드. 로그인하지 않고 보냈으면 없다.
  final String? invite;

  String get senderName => card.name.trim().isEmpty ? tr('친구') : card.name.trim();

  /// '님'을 붙여 부르는 자리. 이름이 없으면 '친구님' 대신 '친구분'.
  String get senderCall => senderCallOf(card.name);

  /// 스토어 링크 referrer에 싣는 값. 오행 개수는 한 자리(0~8)라 이어 붙인다.
  Map<String, String> get query => {
    'ch':
        '1.${card.gan.index}.${card.yearZhi.index}.'
        '${card.elementCounts.join()}',
    'cn': card.name.trim(),
  };

  /// 남이 만든 링크에서 온 값이므로 [SajuCard.fromJson]의 검증을 그대로 거친다.
  static CompatChallenge? fromQuery(Map<String, String> q, {String? invite}) {
    final parts = (q['ch'] ?? '').split('.');
    if (parts.length != 4 || parts[0] != '1') return null;
    final gan = int.tryParse(parts[1]);
    final zhi = int.tryParse(parts[2]);
    final digits = parts[3];
    if (gan == null || zhi == null || !RegExp(r'^\d{5}$').hasMatch(digits)) {
      return null;
    }
    try {
      final card = SajuCard.fromJson({
        'name': _cleanName(q['cn'] ?? ''),
        'gan': gan,
        'yearZhi': zhi,
        'elements': [for (final c in digits.split('')) int.parse(c)],
      });
      return CompatChallenge(card: card, invite: invite);
    } on FormatException {
      return null;
    }
  }

  static String _cleanName(String raw) =>
      raw.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), '').trim();

  Map<String, dynamic> toJson() => {
    'card': card.toJson(),
    if (invite != null) 'invite': invite,
  };

  static CompatChallenge? fromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final card = SajuCard.fromJson(Map<String, dynamic>.from(raw['card']));
      final invite = raw['invite'];
      return CompatChallenge(
        card: card,
        invite: invite is String ? invite : null,
      );
    } catch (_) {
      return null;
    }
  }
}

String senderCallOf(String name) =>
    name.trim().isEmpty ? tr('친구분') : tr('{name}님', {'name': name.trim()});

String challengeLink(CompatChallenge c) => InstallInvite.storeLink(
  source: 'challenge',
  invite: c.invite,
  extra: c.query,
);

/// 점수는 싣지 않는다. 궁금해서 설치하게 만드는 게 이 문구의 일이다.
String challengeShareText(CompatChallenge c) {
  final code = c.invite;
  // 부르는 말은 '님'·'분'으로 끝나 받침이 있으므로 조사는 '이'로 고정이다.
  final head = tr(
    '{sender}이 궁합 도전장을 보냈어요 💌\n'
    '나랑 오늘 궁합 몇 점일까? 생일만 넣으면 바로 나와요.\n'
    '{link}',
    {'sender': c.senderCall, 'link': challengeLink(c)},
  );
  if (code == null) return head;
  return '$head\n'
      '${tr('이미 앱이 있다면 인연 탭에서 초대코드 [{code}]를 입력해 주세요.', {'code': code})}';
}

/// 받은 사람이 결과를 공유할 때는 자기 도전장 링크를 붙인다 — 한 번 받은 사람이
/// 다음 사람에게 보내는 사람이 된다.
String challengeReplyText({
  required String sender,
  required String me,
  required int score,
  required CompatChallenge mine,
}) =>
    tr(
      '{sender} · {me} 오늘 궁합 {score}점 — 너와 나의 운세\n'
      '나랑도 궁합 볼래? 생일만 넣으면 바로 나와요.\n'
      '{link}',
      {'sender': sender, 'me': me, 'score': score, 'link': challengeLink(mine)},
    );

/// 도전장 결과. 상대 생년월일이 없으니 [compatScoreOf]로 점수를 내고,
/// 제목은 내 생일과 도전장 값으로 시드를 잡아 다시 열어도 같게 한다.
class ChallengeResult {
  const ChallengeResult({
    required this.date,
    required this.me,
    required this.sender,
    required this.core,
    required this.headline,
  });

  final DateTime date;
  final SajuCard me;
  final SajuCard sender;
  final CompatScore core;
  final String headline;

  int get score => core.score;
  FortuneTier get tier => core.tier;
}

ChallengeResult challengeResultOf({
  required Profile me,
  required CompatChallenge challenge,
  required DateTime date,
}) {
  final mine = SajuCard.of(me);
  final core = compatScoreOf(mine: mine, theirs: challenge.card, date: date);
  final math.Random rng = Seed.rng(
    birth: me.solarBirth,
    date: date,
    category: 'challenge|${challenge.query['ch']}',
  );
  return ChallengeResult(
    date: date,
    me: mine,
    sender: challenge.card,
    core: core,
    headline: rng.pick(compatHeadlines[core.tier]!),
  );
}
