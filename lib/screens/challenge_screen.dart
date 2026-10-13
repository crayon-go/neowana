import 'dart:async';

import 'package:flutter/material.dart';

import '../core/analytics.dart';
import '../core/auth_service.dart';
import '../core/day_key.dart';
import '../core/install_invite.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/compat_challenge.dart';
import '../data/profile.dart';
import '../data/remote/invite_repo.dart';
import '../data/saju_card.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/score_ring.dart';
import '../widgets/share_card.dart';
import '../widgets/ui.dart';
import 'compat_screen.dart';
import 'profile_gate.dart';

String get _linkNote => tr('링크에는 이름과 사주 요약(일간·띠·오행)만 담겨요.\n생년월일은 담기지 않아요.');

/// 로그인해 있으면 도전장에 초대코드를 붙여, 받은 사람이 바로 인연으로 연결할 수 있게 한다.
/// 코드를 못 받아도 도전장은 보낸다 — 궁합 결과만으로도 설치할 이유가 된다.
Future<String?> _myInviteCode(BuildContext context) async {
  final session = ProfileSessionScope.of(context);
  final uid = session?.uid;
  if (session == null ||
      uid == null ||
      !session.canUseSocial ||
      Prefs.instance.activeUid != uid ||
      AuthService.instance.user?.uid != uid) {
    return null;
  }
  try {
    return await InviteRepo.instance
        .ensureMyCode(expectedUid: uid)
        .timeout(const Duration(seconds: 8));
  } catch (_) {
    return null;
  }
}

Future<CompatChallenge> _myChallenge(
  BuildContext context,
  Profile profile,
) async => CompatChallenge(
  card: SajuCard.of(profile),
  invite: await _myInviteCode(context),
);

/// 상대 생일을 몰라도 보낼 수 있는 궁합. 점수는 받은 사람 폰에서 나온다.
Future<void> sendChallenge(BuildContext context, Profile profile) {
  final card = SajuCard.of(profile);
  return showSharePreview(
    context,
    card: ChallengeTeaserCard(card: card),
    fileName: 'neowana_challenge',
    text: _myChallenge(context, profile).then(challengeShareText),
    type: 'challenge',
    footnote: _linkNote,
  );
}

/// 받은 도전장의 결과. 도전장으로 설치한 첫 실행에 한 번 뜨고, 궁합 보기에서 다시 열 수 있다.
///
/// 보낸 사람의 초대코드가 있으면 `true`로 닫아 인연 탭의 연결 흐름으로 넘긴다.
class ChallengeScreen extends StatefulWidget {
  const ChallengeScreen({
    super.key,
    required this.profile,
    required this.challenge,
    required this.date,
    this.canConnect = true,
  });

  final Profile profile;
  final CompatChallenge challenge;
  final DateTime date;

  /// 인연 탭으로 넘길 수 없는 곳(궁합 보기)에서 열면 연결 버튼 대신 길만 알려 준다.
  final bool canConnect;

  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  late final ChallengeResult _r = challengeResultOf(
    me: widget.profile,
    challenge: widget.challenge,
    date: widget.date,
  );

  @override
  void initState() {
    super.initState();
    Analytics.log('challenge_open', {
      'has_invite': widget.challenge.invite == null ? 0 : 1,
    });
  }

  String get _sender => widget.challenge.senderName;

  String get _me =>
      widget.profile.name.trim().isEmpty ? tr('나') : widget.profile.name.trim();

  Widget _scoreCard() => CompatScoreCard(
    date: _r.date,
    score: _r.score,
    myLabel: _me,
    myAnimal: _r.me.animal,
    partnerLabel: _sender,
    partnerAnimal: _r.sender.animal,
    headline: _r.headline,
    ohaengBond: _r.core.ohaengBond,
    zhiBond: _r.core.zhiBond,
    complementCount: _r.core.complementCount,
  );

  Future<void> _shareResult() => showSharePreview(
    context,
    card: _scoreCard(),
    fileName: 'neowana_challenge_${dayKey(_r.date)}_${_r.score}',
    text: _myChallenge(context, widget.profile).then(
      (mine) => challengeReplyText(
        sender: _sender,
        me: _me,
        score: _r.score,
        mine: mine,
      ),
    ),
    type: 'challenge_reply',
    footnote: _linkNote,
  );

  void _connect() {
    InstallInvite.instance.useChallengeInvite(widget.challenge);
    Analytics.log('challenge_connect');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(_r.score);
    final hasInvite = widget.challenge.invite != null;
    final canConnect = hasInvite && widget.canConnect;

    return Scaffold(
      appBar: AppBar(title: Text(tr('궁합 도전장'))),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: Sp.pageInsets,
                children: [
                  AppCard(
                    gradient: true,
                    padding: const EdgeInsets.fromLTRB(
                      Sp.xl,
                      Sp.xxl,
                      Sp.xl,
                      Sp.xl,
                    ),
                    child: Column(
                      children: [
                        Text(
                          tr('💌 {sender}이 보낸 도전장', {
                            'sender': widget.challenge.senderCall,
                          }),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.labelLarge?.copyWith(color: AppTheme.gold),
                        ),
                        const SizedBox(height: Sp.sm),
                        Text(
                          tr('{me} · {sender} 오늘 궁합', {
                            'me': _me,
                            'sender': _sender,
                          }),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleMedium,
                        ),
                        const SizedBox(height: Sp.xl),
                        ScoreRing(
                          score: _r.score,
                          label: tr('오늘 궁합'),
                          size: 180,
                        ),
                        const SizedBox(height: Sp.md),
                        Text(
                          compatTierLabel(_r.tier),
                          style: t.labelMedium?.copyWith(
                            color: color,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: Sp.md),
                        Text(
                          _r.headline,
                          textAlign: TextAlign.center,
                          style: t.titleSmall?.copyWith(
                            fontSize: 17,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.md),
                  if (canConnect) ...[
                    FilledButton.icon(
                      onPressed: _connect,
                      icon: const Icon(Icons.favorite_rounded, size: 20),
                      label: Text(
                        tr('{sender}과 인연 맺기', {
                          'sender': widget.challenge.senderCall,
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: Sp.sm),
                    Footnote(
                      tr(
                        '연결하면 인연 지도에서 매일 궁합을 볼 수 있어요.\n'
                        '로그인이 필요해요.',
                      ),
                      center: true,
                    ),
                    const SizedBox(height: Sp.md),
                  ],
                  if (hasInvite && !canConnect) ...[
                    Footnote(
                      tr("인연 탭의 '받은 초대'에서 {sender}과 연결할 수 있어요.", {
                        'sender': widget.challenge.senderCall,
                      }),
                      center: true,
                    ),
                    const SizedBox(height: Sp.md),
                  ],
                  OutlinedButton.icon(
                    onPressed: _shareResult,
                    icon: const Icon(
                      Icons.ios_share_rounded,
                      size: 20,
                      color: AppTheme.gold,
                    ),
                    label: Text(
                      tr('결과 공유하기'),
                      style: const TextStyle(color: AppTheme.gold),
                    ),
                  ),
                  const SizedBox(height: Sp.sm),
                  OutlinedButton.icon(
                    onPressed: () => sendChallenge(context, widget.profile),
                    icon: const Icon(
                      Icons.send_rounded,
                      size: 20,
                      color: AppTheme.gold,
                    ),
                    label: Text(
                      tr('다른 친구에게 도전장 보내기'),
                      style: const TextStyle(color: AppTheme.gold),
                    ),
                  ),
                  const SizedBox(height: Sp.section),
                  SectionHeader(tr('이 점수의 근거')),
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Sp.xl,
                      vertical: Sp.xs,
                    ),
                    child: Column(
                      children: [
                        for (final f in _r.core.factors) ...[
                          CompatFactorRow(factor: f),
                          if (f != _r.core.factors.last) const Divider(),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Sp.md),
                  Footnote(
                    tr(
                      '보낸 사람의 생년월일은 받지 않고, 링크에 담긴 사주 요약으로 계산해요. '
                      '궁합 보기와 같은 방식이며, 결과는 오락용 콘텐츠로 실제 관계를 예측하지 않아요.',
                    ),
                  ),
                ],
              ),
            ),
            const BannerAdSlot(),
          ],
        ),
      ),
    );
  }
}

/// 도전장 이미지. 점수 자리를 물음표로 비워 둔다.
class ChallengeTeaserCard extends StatelessWidget {
  const ChallengeTeaserCard({super.key, required this.card});

  final SajuCard card;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      gradient: true,
      padding: const EdgeInsets.fromLTRB(Sp.xxl, Sp.xxl, Sp.xxl, Sp.xl),
      child: Column(
        children: [
          Text(
            tr('궁합 도전장'),
            style: t.labelMedium?.copyWith(
              color: AppTheme.gold,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: Sp.md),
          Text(
            tr('{sender}과 나', {'sender': senderCallOf(card.name)}),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.titleMedium,
          ),
          const SizedBox(height: Sp.xs),
          Text(tr('오늘 궁합 몇 점일까?'), style: t.headlineSmall),
          const SizedBox(height: Sp.xl),
          Container(
            width: 132,
            height: 132,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.ink.withValues(alpha: 0.35),
              border: Border.all(
                color: AppTheme.gold.withValues(alpha: 0.55),
                width: 6,
              ),
            ),
            child: const Text(
              '?',
              style: TextStyle(
                color: AppTheme.gold,
                fontSize: 60,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
          const SizedBox(height: Sp.xl),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.sm,
            runSpacing: Sp.sm,
            children: [
              Pill(
                tr('{animal}띠', {'animal': card.animal}),
                color: AppTheme.goldSoft,
              ),
              Pill(
                tr('{gan}{ohaeng} 일간', {
                  'gan': card.gan.label,
                  'ohaeng': card.gan.ohaeng.label,
                }),
                color: AppTheme.goldSoft,
              ),
            ],
          ),
          const SizedBox(height: Sp.lg),
          Text(
            tr('생일만 넣으면 바로 나와요'),
            textAlign: TextAlign.center,
            style: t.bodyMedium,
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
