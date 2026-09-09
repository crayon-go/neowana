import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/day_key.dart';
import '../core/notifications.dart';
import '../core/prefs.dart';
import '../core/record_store.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/day_record.dart';
import '../data/fortune.dart';
import '../data/fortune_engine.dart';
import '../data/profile.dart';
import '../data/record_stats.dart';
import '../data/saju.dart';
import '../data/zodiac_engine.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/hit_chips.dart';
import '../widgets/score_ring.dart';
import 'compat_screen.dart';
import 'detail_screen.dart';
import 'record_screen.dart';
import 'saju_screen.dart';
import 'settings_screen.dart';
import 'tarot_screen.dart';
import 'zodiac_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onProfileChanged});

  final VoidCallback onProfileChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _engine = FortuneEngine();

  late Profile _profile;
  late DailyFortune _fortune;
  int _streak = 0;

  /// 적중을 물어볼 어제 날짜. 물어볼 것이 없으면 null.
  String? _promptKey;

  /// 어제 운세. 저장해둔 것이 아니라 날짜로 다시 만든 것이다.
  DailyFortune? _yesterday;

  /// 이번 화면에서 방금 답했는지 (답한 뒤에는 카드가 접힌 형태로 남는다)
  bool _answered = false;

  @override
  void initState() {
    super.initState();
    _profile = Prefs.instance.profile!;
    _fortune = _engine.generate(_profile, Today.instance.date);

    // `touchStreak`가 마지막 방문일을 오늘로 덮어쓰기 **전에** 읽어야 한다.
    // `_initSession`의 첫 await보다 앞이므로 여기서 계산하는 것이 안전하다.
    _promptKey = RecordStore.instance.pendingPromptKey(
      today: Today.instance.date,
      lastOpenKey: Prefs.instance.lastOpenKey,
    );
    final yesterday = _promptKey == null ? null : parseDayKey(_promptKey!);
    if (yesterday != null) {
      _yesterday = _engine.generate(_profile, yesterday);
    }

    _initSession();
  }

  Future<void> _answerYesterday(Hit hit) async {
    final key = _promptKey;
    if (key == null) return;
    await RecordStore.instance.setHit(key, hit, total: _yesterday?.total);
    if (mounted) setState(() => _answered = true);
  }

  Future<void> _openRecords() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RecordScreen(profile: _profile)),
    );
    if (mounted) setState(() {});
  }

  /// 사주와 궁합은 콘텐츠가 길어 다 읽고 돌아오는 시점이 전면광고를 띄울 만한
  /// 유일하게 자연스러운 지점이다. 실행 직후·기록 화면·피드백 직후에는
  /// 절대 띄우지 않는다.
  Future<void> _openSaju() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SajuScreen(profile: _profile)),
    );
    if (!mounted) return;
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _openCompat() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompatScreen(
          profile: _profile,
          date: Today.instance.date,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {}); // 최근 본 상대 부제목 갱신
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _openZodiac() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ZodiacScreen(
          profile: _profile,
          date: Today.instance.date,
        ),
      ),
    );
    if (!mounted) return;
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _initSession() async {
    final streak = await Prefs.instance.touchStreak(Today.instance.date);
    if (mounted) setState(() => _streak = streak);

    // 알림 권한은 운세를 이미 보여준 뒤에 요청한다.
    // 가치를 먼저 보여주면 허용률이 크게 오른다.
    await Future.delayed(const Duration(milliseconds: 2500));
    if (!mounted) return;
    await Notifications.instance.requestPermission();
    await Notifications.instance.scheduleDaily();
  }

  void _reload() {
    setState(() {
      _profile = Prefs.instance.profile!;
      _fortune = _engine.generate(_profile, Today.instance.date);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = Today.instance.date;
    final greeting = _profile.name.isEmpty ? '오늘의 운세' : '${_profile.name}님의 운세';

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  // ── 헤더 ──────────────────────────────────
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${now.month}월 ${now.day}일 ${_weekday(now)}',
                              style: t.labelSmall,
                            ),
                            const SizedBox(height: 2),
                            Text(greeting, style: t.titleLarge),
                          ],
                        ),
                      ),
                      if (_streak > 1) _StreakBadge(days: _streak),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined,
                            color: AppTheme.textDim, size: 22),
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SettingsScreen(onProfileChanged: _reload),
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // ── 총운 ──────────────────────────────────
                  Center(child: ScoreRing(score: _fortune.total, label: '총운')),
                  const SizedBox(height: 22),
                  Text(
                    _fortune.headline,
                    textAlign: TextAlign.center,
                    style: t.titleLarge?.copyWith(color: AppTheme.goldSoft),
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      _fortune.summary,
                      textAlign: TextAlign.center,
                      style: t.bodyLarge,
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ── 어제 운세 적중 확인 ────────────────────
                  if (_yesterday != null) ...[
                    _YesterdayPrompt(
                      fortune: _yesterday!,
                      answered: _answered,
                      onAnswer: _answerYesterday,
                      onOpenRecords: _openRecords,
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── 상세 잠금 해제 (리워드 광고) ───────────
                  _UnlockCard(
                    date: _fortune.date,
                    onOpen: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DetailScreen(fortune: _fortune),
                        ),
                      );
                      if (mounted) setState(() {}); // 잠금 상태 갱신
                    },
                  ),

                  const SizedBox(height: 28),

                  // ── 카테고리 ──────────────────────────────
                  Text('세부 운세', style: t.titleMedium),
                  const SizedBox(height: 12),
                  for (final c in _fortune.categories) ...[
                    _CategoryCard(category: c),
                    const SizedBox(height: 10),
                  ],

                  const SizedBox(height: 20),

                  // ── 행운 아이템 ────────────────────────────
                  _LuckyCard(lucky: _fortune.lucky),

                  const SizedBox(height: 20),

                  // ── 더 보기 ───────────────────────────────
                  Text('더 보기', style: t.titleMedium),
                  const SizedBox(height: 12),
                  _MoreEntry(
                    emoji: '🃏',
                    title: '타로 3장 뽑기',
                    subtitle: Prefs.instance.canDrawTarot(Today.instance.date)
                        ? '오늘 아직 뽑지 않았어요'
                        : '내일 다시 뽑을 수 있어요',
                    highlight: Prefs.instance.canDrawTarot(Today.instance.date),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TarotScreen(profile: _profile),
                        ),
                      );
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 10),
                  _MoreEntry(
                    emoji: '📖',
                    title: '내 운세 기록',
                    subtitle: _recordSubtitle(),
                    onTap: _openRecords,
                  ),
                  const SizedBox(height: 10),
                  _MoreEntry(
                    emoji: '🧭',
                    title: '내 사주 원국',
                    subtitle: _sajuSubtitle(),
                    onTap: _openSaju,
                  ),
                  const SizedBox(height: 10),
                  _MoreEntry(
                    emoji: '💞',
                    title: '궁합 보기',
                    subtitle: _compatSubtitle(),
                    onTap: _openCompat,
                  ),
                  const SizedBox(height: 10),
                  _MoreEntry(
                    emoji: '🐉',
                    title: '띠·별자리 운세',
                    subtitle: _zodiacSubtitle(),
                    onTap: _openZodiac,
                  ),

                  const SizedBox(height: 24),
                  Text(
                    '본 서비스는 엔터테인먼트 목적으로 제공됩니다.',
                    textAlign: TextAlign.center,
                    style: t.labelSmall,
                  ),
                ],
              ),
            ),

            // 배너는 스크롤과 무관하게 하단에 고정 — 노출 시간이 길어져 수익이 높다
            const BannerAdSlot(),
          ],
        ),
      ),
    );
  }

  String _sajuSubtitle() {
    final self = SajuChart.of(_profile).self;
    return '${self.label}${self.ohaeng.label} 일간 · 네 기둥과 오행';
  }

  /// 내 띠의 오늘 순위를 미리 보여준다. 순위가 궁금해서 눌리는 항목이라
  /// "띠별 운세 보기"보다 이쪽이 훨씬 많이 열린다.
  String _zodiacSubtitle() {
    final label = '${_profile.animalZhi.animal}띠';
    final rank =
        ZodiacEngine.boardOf(SignKind.animal, Today.instance.date).rankOf(label);
    return '$label 오늘 $rank위 · 12개 순위 보기';
  }

  String _compatSubtitle() {
    final recent = Prefs.instance.partners;
    if (recent.isEmpty) return '상대 생년월일로 오행·띠 관계 계산';
    final name = recent.first.name.trim();
    return name.isEmpty ? '최근 본 상대 다시 보기' : '$name님과 다시 보기';
  }

  String _recordSubtitle() {
    final stats = RecordStore.instance.stats;
    if (stats.recordedDays == 0) return '운세가 맞았는지 기록해보세요';
    if (stats.hitPercent != null) {
      return '${stats.recordedDays}일 기록 · 적중률 ${stats.hitPercent}%';
    }
    return '${stats.recordedDays}일 기록했어요';
  }

  String _weekday(DateTime d) =>
      const ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'][d.weekday - 1];
}

class _StreakBadge extends StatelessWidget {
  const _StreakBadge({required this.days});
  final int days;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.inkLift,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '🔥 $days일 연속',
        style: const TextStyle(
          color: AppTheme.goldSoft,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 리워드 광고 유도 카드.
///
/// 문구가 매출을 결정한다. "광고 보기"라고 쓰면 아무도 안 누른다.
/// 얻는 것을 앞에 놓고, 광고는 수단으로 뒤에 붙인다.
class _UnlockCard extends StatelessWidget {
  const _UnlockCard({required this.date, required this.onOpen});

  final DateTime date;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final unlocked = Prefs.instance.isUnlocked(Prefs.featureDetail, date);

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFF2E2A5C), Color(0xFF3E3468)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.28)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    unlocked ? '상세 운세 보기' : '오늘의 상세 운세',
                    style: const TextStyle(
                      color: AppTheme.text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    unlocked
                        ? '심층 해설 · 시간대별 흐름 · 오늘의 조언'
                        : '시간대별 흐름과 오늘의 조언까지\n짧은 영상 하나로 전부 열립니다',
                    style: const TextStyle(
                      color: AppTheme.textDim,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.gold,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                unlocked ? Icons.arrow_forward_rounded : Icons.lock_open_rounded,
                color: AppTheme.ink,
                size: 21,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category});
  final CategoryFortune category;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.tierColor(category.score);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(category.kind.emoji, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 7),
              Text(
                category.kind.label,
                style: const TextStyle(
                  color: AppTheme.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '${category.score}',
                style: TextStyle(
                  color: color,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 점수 바 — 숫자만 있으면 비교가 안 되고, 바가 있으면 한눈에 들어온다
          _ScoreBar(score: category.score, color: color),
          const SizedBox(height: 12),
          Text(
            category.text,
            style: const TextStyle(color: AppTheme.textDim, fontSize: 13.5, height: 1.6),
          ),
        ],
      ),
    );
  }
}

/// 점수 바. 0에서 목표 점수까지 차오른다.
class _ScoreBar extends StatelessWidget {
  const _ScoreBar({required this.score, required this.color});

  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(color: AppTheme.inkLift),
            Align(
              alignment: Alignment.centerLeft,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: score / 100),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => FractionallySizedBox(
                  widthFactor: value,
                  child: Container(color: color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LuckyCard extends StatelessWidget {
  const _LuckyCard({required this.lucky});
  final LuckySet lucky;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '오늘의 행운',
            style: TextStyle(
              color: AppTheme.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _LuckyItem(
                  label: '색',
                  value: lucky.color.name,
                  swatch: Color(lucky.color.hex),
                ),
              ),
              Expanded(child: _LuckyItem(label: '숫자', value: '${lucky.number}')),
              Expanded(child: _LuckyItem(label: '방향', value: lucky.direction)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _LuckyItem(label: '아이템', value: lucky.item)),
              Expanded(child: _LuckyItem(label: '음식', value: lucky.food)),
            ],
          ),
        ],
      ),
    );
  }
}

class _LuckyItem extends StatelessWidget {
  const _LuckyItem({required this.label, required this.value, this.swatch});

  final String label;
  final String value;
  final Color? swatch;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textDim, fontSize: 11.5)),
        const SizedBox(height: 5),
        Row(
          children: [
            if (swatch != null) ...[
              Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(color: swatch, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 어제 운세가 맞았는지 되묻는 카드.
///
/// 이 앱의 리텐션 장치 중 가장 강한 것이다. 다른 운세 앱은 오늘만 보여주고
/// 끝나지만, 어제 것을 되물으면 (1) 내일 다시 열 이유가 생기고
/// (2) 답이 쌓여 나만의 적중률이 되며 (3) 기록이 쌓이면 앱을 지우기 어려워진다.
///
/// **여기에는 광고를 걸지 않는다.** 통행료를 받는 순간 루프가 끊긴다.
class _YesterdayPrompt extends StatelessWidget {
  const _YesterdayPrompt({
    required this.fortune,
    required this.answered,
    required this.onAnswer,
    required this.onOpenRecords,
  });

  final DailyFortune fortune;
  final bool answered;
  final ValueChanged<Hit> onAnswer;
  final VoidCallback onOpenRecords;

  @override
  Widget build(BuildContext context) {
    final d = fortune.date;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.2)),
      ),
      child: answered
          ? _Answered(onOpenRecords: onOpenRecords)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '어제 운세는 어땠나요?',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '${d.month}월 ${d.day}일 · ${fortune.total}점\n"${fortune.headline}"',
                  style: const TextStyle(
                    color: AppTheme.textDim,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 16),
                HitChips(onSelect: onAnswer),
              ],
            ),
    );
  }
}

class _Answered extends StatelessWidget {
  const _Answered({required this.onOpenRecords});
  final VoidCallback onOpenRecords;

  @override
  Widget build(BuildContext context) {
    final stats = RecordStore.instance.stats;
    final remaining = RecordStats.minRatedDays - stats.ratedDays;

    return InkWell(
      onTap: onOpenRecords,
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: AppTheme.gold, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              stats.hitPercent != null
                  ? '기록했어요 · 나의 적중률 ${stats.hitPercent}%'
                  : '기록했어요 · $remaining일 더 쌓으면 적중률이 나와요',
              style: const TextStyle(
                color: AppTheme.text,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Icon(Icons.chevron_right, color: AppTheme.textDim),
        ],
      ),
    );
  }
}

/// 홈 하단 "더 보기" 목록의 한 줄.
class _MoreEntry extends StatelessWidget {
  const _MoreEntry({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// 지금 할 수 있는 일이면 설명을 금색으로 강조한다.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.inkSoft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppTheme.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: highlight ? AppTheme.gold : AppTheme.textDim,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppTheme.textDim),
          ],
        ),
      ),
    );
  }
}
