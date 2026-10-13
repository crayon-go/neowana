import 'package:flutter/material.dart';

import '../core/ad_service.dart';
import '../core/day_key.dart';
import '../core/lang.dart';
import '../core/seed.dart';
import '../core/invite_pass.dart';
import '../core/notifications.dart';
import '../core/prefs.dart';
import '../core/record_store.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/content/mascot_lines.dart';
import '../data/day_record.dart';
import '../data/fortune.dart';
import '../data/fortune_engine.dart';
import '../data/new_year.dart';
import '../data/profile.dart';
import '../data/record_stats.dart';
import '../data/saju.dart';
import '../data/saju_card.dart';
import '../data/streak_milestone.dart';
import '../data/zodiac_engine.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/celebration.dart';
import '../widgets/daily_share_card.dart';
import '../widgets/diary_sheet.dart';
import '../widgets/hit_chips.dart';
import '../widgets/home_motion.dart';
import '../widgets/mascot.dart';
import '../widgets/score_ring.dart';
import '../widgets/share_card.dart';
import '../widgets/streak_card.dart';
import '../widgets/ui.dart';
import 'challenge_screen.dart';
import 'compat_screen.dart';
import 'detail_screen.dart';
import 'group_compat_screen.dart';
import 'new_year_screen.dart';
import 'record_screen.dart';
import 'saju_screen.dart';
import 'settings_screen.dart';
import 'tarot_screen.dart';
import 'zodiac_screen.dart';
import '../widgets/character_hop.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onProfileChanged});

  final VoidCallback onProfileChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _engine = FortuneEngine();

  late Profile _profile;
  late final String? _accountUid;
  late DailyFortune _fortune;
  int _streak = 0;
  final _scroll = ScrollController();
  late final RecordStore _records;
  bool _editingDiary = false;

  /// 적중을 물어볼 어제 날짜. 물어볼 것이 없으면 null.
  String? _promptKey;

  /// 어제 운세. 저장해둔 것이 아니라 날짜로 다시 만든 것이다.
  DailyFortune? _yesterday;

  /// 이번 화면에서 방금 답했는지 (답한 뒤에는 카드가 접힌 형태로 남는다)
  bool _answered = false;

  @override
  void dispose() {
    _records.changes.removeListener(_recordsChanged);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _accountUid = Prefs.instance.activeUid;
    _profile = Prefs.instance.profile!;
    _records = RecordStore.instance;
    _records.changes.addListener(_recordsChanged);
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

  void _recordsChanged() {
    if (!mounted || !identical(_records, RecordStore.current)) return;
    setState(() {
      _answered = _promptKey != null && _records.get(_promptKey!)?.hit != null;
    });
  }

  Future<void> _editToday() async {
    if (_editingDiary ||
        Prefs.instance.activeUid != _accountUid ||
        !identical(_records, RecordStore.current)) {
      return;
    }
    final key = dayKey(_fortune.date);
    final record = _records.get(key);
    setState(() => _editingDiary = true);
    try {
      await showDiarySheet(
        context,
        title: tr('{m}월 {d}일 한 줄 기록', {
          'm': _fortune.date.month,
          'd': _fortune.date.day,
        }),
        initial: record?.diary,
        onSave: (text) async {
          if (!identical(_records, RecordStore.current) ||
              Prefs.instance.activeUid != _accountUid) {
            throw StateError('Record scope changed');
          }
          if (record == null && text.trim().isEmpty) return;
          await _records.setDiary(
            key,
            text,
            total: record == null ? _fortune.total : record.total,
          );
        },
      );
    } finally {
      if (mounted) setState(() => _editingDiary = false);
    }
  }

  Future<void> _openTarot() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TarotScreen(profile: _profile)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _answerYesterday(Hit hit) async {
    if (!mounted || Prefs.instance.activeUid != _accountUid) return;
    final key = _promptKey;
    if (key == null) return;
    final store = RecordStore.instance;
    try {
      await store.setHit(key, hit);
      if (mounted && identical(store, RecordStore.instance)) {
        setState(() => _answered = true);
      }
    } catch (_) {
      if (mounted && identical(store, RecordStore.instance)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('기록을 저장하지 못했어요. 다시 시도해 주세요.'))),
        );
      }
    }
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
    setState(() {}); // 사주 끝의 '다음엔 어디로'에서 궁합을 봤으면 최근 상대가 바뀐다
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _openCompat() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CompatScreen(profile: _profile, date: Today.instance.date),
      ),
    );
    if (!mounted) return;
    setState(() {}); // 최근 본 상대 부제목 갱신
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _openGroupCompat() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            GroupCompatScreen(profile: _profile, date: Today.instance.date),
      ),
    );
    if (!mounted) return;
    setState(() {}); // 직접 추가한 사람이 궁합 보기의 최근 상대에도 들어간다
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _shareToday() => showSharePreview(
    context,
    card: DailyShareCard(name: _profile.name, fortune: _fortune),
    fileName: 'neowana_today_${dayKey(_fortune.date)}',
    text: dailyShareText(_profile.name, _fortune),
    type: 'daily',
  );

  /// 10월부터 2월까지는 신년운세를 찾는 철이라 눈에 띄게 둔다.
  ({int year, String name, bool season}) get _newYear {
    final today = Today.instance.date;
    final year = newYearOf(today);
    return (
      year: year,
      name: tr('{label}년', {'label': yearPillarOf(year).label}),
      season: today.month >= 10 || today.month <= 2,
    );
  }

  Future<void> _openNewYear() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            NewYearScreen(profile: _profile, date: Today.instance.date),
      ),
    );
    if (!mounted) return;
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _openZodiac() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            ZodiacScreen(profile: _profile, date: Today.instance.date),
      ),
    );
    if (!mounted) return;
    await AdService.instance.maybeShowInterstitial();
  }

  Future<void> _initSession() async {
    try {
      final streak = await Prefs.instance.touchStreak(Today.instance.date);
      if (mounted) setState(() => _streak = streak);
    } catch (_) {
      debugPrint('방문 기록을 저장하지 못했어요.');
    }

    await _prepareNotifications();
    await _celebrateStreak();
  }

  /// 연속 방문 기념일이면 하루에 한 번 축하 시트를 띄운다. 알림 준비가 끝난 뒤에
  /// 띄워야 한다 — 시트가 열려 있으면 그 준비를 건너뛴다.
  Future<void> _celebrateStreak() async {
    if (!mounted || Prefs.instance.activeUid != _accountUid) return;
    final days = _streak;
    final today = Today.instance.date;
    if (streakMilestoneAt(days) == null ||
        Prefs.instance.wasStreakCelebrated(today, days) ||
        ModalRoute.of(context)?.isCurrent != true ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    try {
      await Prefs.instance.markStreakCelebrated(today, days);
    } catch (_) {
      debugPrint('기념 기록을 저장하지 못했어요.');
      return;
    }
    if (!mounted) return;
    await showStreakSheet(context, profile: _profile, streak: days);
  }

  Future<void> _prepareNotifications() async {
    // 알림 권한은 운세를 이미 보여준 뒤에 요청한다.
    // 가치를 먼저 보여주면 허용률이 크게 오른다.
    await Future.delayed(const Duration(milliseconds: 2500));
    if (!mounted) return;
    try {
      if (!Prefs.instance.notifyEnabled) {
        await Notifications.instance.cancelAll();
        return;
      }
      if (ModalRoute.of(context)?.isCurrent != true ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final granted = await Notifications.instance.requestPermission();
      if (!mounted || !Prefs.instance.notifyEnabled) return;
      if (!granted) {
        await Prefs.instance.setNotifyEnabled(false);
        await Notifications.instance.cancelAll();
        return;
      }
      await Notifications.instance.scheduleDaily();
    } catch (_) {
      debugPrint('알림을 준비하지 못했어요. 설정에서 다시 시도할 수 있어요.');
    }
  }

  void _reload() {
    if (!mounted || Prefs.instance.activeUid != _accountUid) return;
    final profile = Prefs.instance.profile;
    if (profile?.isValid != true) return;
    setState(() {
      _profile = profile!;
      _fortune = _engine.generate(_profile, Today.instance.date);
    });
    widget.onProfileChanged();
  }

  /// 총운 링. 운이 아주 좋은 날은 링이 다 차오를 때쯤 금빛 가루가 한 번 터진다.
  Widget _ring() {
    final ring = Center(
      child: ScoreRing(score: _fortune.total, label: tr('총운')),
    );
    if (_fortune.total < 85) return ring;
    return CelebrationBurst(
      strength: 0.75,
      origin: Alignment.center,
      delay: const Duration(milliseconds: 900),
      child: ring,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final now = Today.instance.date;
    final greeting = _profile.name.isEmpty
        ? tr('오늘의 운세')
        : tr('{name}님의 운세', {'name': _profile.name});

    return Scaffold(
      body: Stack(
        children: [
          // 맨 위 밤하늘. 스크롤하면 절반 속도로 따라 올라간다.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: HomeSky(
              dayElement: dayPillarOf(now).gan.ohaeng,
              scroll: _scroll,
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: Sp.pageInsets,
                    children: [
                      // ── 헤더 ──────────────────────────────────
                      StaggerIn(
                        index: 0,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // 내 일간 오행 캐릭터가 인사한다. 열릴 때 한 번 폴짝 뛴다.
                            CharacterHop(
                              element: SajuCard.of(_profile).gan.ohaeng,
                              seed: 'home|me',
                              size: 44,
                            ),
                            const SizedBox(width: Sp.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr('{m}월 {d}일 {weekday}', {
                                      'm': now.month,
                                      'd': now.day,
                                      'weekday': _weekday(now),
                                    }),
                                    style: t.labelMedium,
                                  ),
                                  const SizedBox(height: Sp.xs),
                                  Text(greeting, style: t.titleLarge),
                                ],
                              ),
                            ),
                            if (_streak > 1) ...[
                              Semantics(
                                button: true,
                                label: tr('{n}일 연속, 기념 카드 보기', {'n': _streak}),
                                excludeSemantics: true,
                                child: InkWell(
                                  key: const ValueKey('streak-pill'),
                                  borderRadius: BorderRadius.circular(Rad.pill),
                                  onTap: () => showStreakSheet(
                                    context,
                                    profile: _profile,
                                    streak: _streak,
                                  ),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    child: Center(
                                      child: Pill(
                                        tr('🔥 {n}일 연속', {'n': _streak}),
                                        color: AppTheme.goldSoft,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: Sp.xs),
                            ],
                            IconButton(
                              tooltip: tr('설정'),
                              icon: const Icon(
                                Icons.settings_outlined,
                                color: AppTheme.textDim,
                                size: 24,
                              ),
                              onPressed: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => SettingsScreen(
                                      onProfileChanged: _reload,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: Sp.md),
                      // 자주 여는 세 기능은 긴 운세를 끝까지 읽지 않아도 찾을 수 있다.
                      Wrap(
                        key: const ValueKey('home-shortcuts'),
                        spacing: Sp.sm,
                        runSpacing: Sp.xs,
                        children: [
                          _HomeShortcut(
                            icon: Icons.style_outlined,
                            label: tr('타로'),
                            tooltip: Prefs.instance.canDrawTarot(now)
                                ? tr('타로 3장 뽑기')
                                : tr('오늘의 카드 다시 보기'),
                            onTap: _openTarot,
                          ),
                          _HomeShortcut(
                            icon: Icons.favorite_border_rounded,
                            label: tr('궁합'),
                            tooltip: _compatSubtitle(),
                            onTap: _openCompat,
                          ),
                          _HomeShortcut(
                            icon: Icons.explore_outlined,
                            label: tr('내 사주'),
                            tooltip: _sajuSubtitle(),
                            onTap: _openSaju,
                          ),
                        ],
                      ),
                      const SizedBox(height: Sp.lg),

                      // ── 총운 ──────────────────────────────────
                      StaggerIn(index: 1, child: _ring()),
                      const SizedBox(height: Sp.xxl),
                      StaggerIn(
                        index: 2,
                        child: Text(
                          _fortune.headline,
                          textAlign: TextAlign.center,
                          style: t.headlineSmall?.copyWith(
                            color: AppTheme.goldSoft,
                          ),
                        ),
                      ),
                      const SizedBox(height: Sp.md),
                      StaggerIn(
                        index: 3,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Sp.sm,
                          ),
                          child: Text(
                            _fortune.summary,
                            textAlign: TextAlign.center,
                            style: t.bodyLarge,
                          ),
                        ),
                      ),
                      const SizedBox(height: Sp.xl),
                      // 다온이 오늘 할 일 하나를 짚어 준다(헤드라인을 되풀이하지 않는다).
                      StaggerIn(
                        index: 4,
                        child: MascotSays(
                          key: const ValueKey('home-mascot'),
                          pose: _daonPoseOf(FortuneTier.of(_fortune.total)),
                          // 앱을 켜고 처음 볼 때만 손을 흔들고 오늘의 표정으로 돌아온다.
                          motion: MascotMotion.daonWave,
                          motionOnce: 'home-wave',
                          motionDelay: const Duration(milliseconds: 700),
                          text: homeMascotLine(
                            _fortune,
                            Seed.rng(
                              birth: _profile.solarBirth,
                              date: _fortune.date,
                              category: 'mascot_home',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: Sp.lg),
                      StaggerIn(
                        index: 4,
                        child: Center(
                          child: OutlinedButton.icon(
                            onPressed: _shareToday,
                            icon: const Icon(
                              Icons.ios_share_rounded,
                              size: 20,
                              color: AppTheme.gold,
                            ),
                            label: Text(
                              tr('오늘 운세 공유하기'),
                              style: const TextStyle(color: AppTheme.gold),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: Sp.section),

                      // ── 어제 운세 적중 확인 ────────────────────
                      if (_yesterday != null) ...[
                        _YesterdayPrompt(
                          fortune: _yesterday!,
                          answered: _answered,
                          onAnswer: _answerYesterday,
                          onOpenRecords: _openRecords,
                        ),
                        const SizedBox(height: Sp.md),
                      ],

                      // ── 상세 잠금 해제 (리워드 광고) ───────────
                      StaggerIn(
                        index: 5,
                        child: _UnlockCard(
                          date: _fortune.date,
                          onOpen: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DetailScreen(
                                  fortune: _fortune,
                                  profile: _profile,
                                ),
                              ),
                            );
                            if (mounted) setState(() {}); // 잠금 상태 갱신
                          },
                        ),
                      ),

                      const SizedBox(height: Sp.section),

                      EntryTile(
                        key: const ValueKey('home-challenge'),
                        leading: const Icon(
                          Icons.forward_to_inbox_outlined,
                          color: AppTheme.gold,
                        ),
                        title: tr('친구와 나는 어떤 조합일까?'),
                        subtitle: tr('상대 생일을 몰라도 괜찮아요. 궁합 도전장을 보내 보세요.'),
                        onTap: () => sendChallenge(context, _profile),
                      ),
                      const SizedBox(height: Sp.section),

                      // ── 카테고리 ──────────────────────────────
                      SectionHeader(tr('세부 운세')),
                      for (final c in _fortune.categories) ...[
                        _CategoryCard(category: c),
                        if (c != _fortune.categories.last)
                          const SizedBox(height: Sp.md),
                      ],

                      const SizedBox(height: Sp.section),

                      // ── 행운 아이템 ────────────────────────────
                      SectionHeader(tr('오늘의 행운')),
                      _LuckyCard(lucky: _fortune.lucky),

                      const SizedBox(height: Sp.section),

                      // 운세를 읽은 자리에서 내 하루를 남기고, 기록 탭에서 다시 본다.
                      AppCard(
                        key: const ValueKey('home-diary'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('오늘, 기억하고 싶은 일'), style: t.titleMedium),
                            const SizedBox(height: Sp.sm),
                            Text(
                              _records.get(dayKey(_fortune.date))?.diary ??
                                  tr('오늘 있었던 일과 기분을 한 줄로 남겨요.'),
                              style: t.bodyMedium,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: Sp.sm),
                            TextButton.icon(
                              onPressed: _editingDiary ? null : _editToday,
                              icon: const Icon(Icons.edit_note_rounded),
                              label: Text(
                                _records.get(dayKey(_fortune.date))?.diary ==
                                        null
                                    ? tr('한 줄 남기기')
                                    : tr('기록 수정하기'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Sp.section),

                      // ── 더 보기 ───────────────────────────────
                      SectionHeader(tr('더 보기')),
                      EntryTile(
                        leading: const EmojiBadge('🎍'),
                        title: tr('{year} 신년운세', {'year': _newYear.year}),
                        subtitle: tr('{name} · 나에게 어떤 해일까', {
                          'name': _newYear.name,
                        }),
                        highlight: _newYear.season,
                        onTap: _openNewYear,
                      ),
                      const SizedBox(height: Sp.sm),
                      EntryTile(
                        leading: const EmojiBadge('📖'),
                        title: tr('내 운세 기록'),
                        subtitle: _recordSubtitle(),
                        onTap: _openRecords,
                      ),
                      const SizedBox(height: Sp.sm),
                      EntryTile(
                        leading: const EmojiBadge('👯'),
                        title: tr('모임 궁합'),
                        subtitle: tr('친구 여럿의 궁합을 한 장에'),
                        onTap: _openGroupCompat,
                      ),
                      const SizedBox(height: Sp.sm),
                      EntryTile(
                        leading: const EmojiBadge('🐉'),
                        title: tr('띠·별자리 운세'),
                        subtitle: _zodiacSubtitle(),
                        onTap: _openZodiac,
                      ),

                      const SizedBox(height: Sp.section),
                      Footnote(
                        tr(
                          '오늘의 운세는 생년 정보와 날짜에 따라 구성한 오락용 콘텐츠예요. '
                          '총운은 세부 점수의 평균이 아니며, 사주 원국 계산과는 별개예요.',
                        ),
                        center: true,
                      ),
                    ],
                  ),
                ),

                // 배너는 스크롤과 무관하게 하단에 고정 — 노출 시간이 길어져 수익이 높다
                const BannerAdSlot(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _sajuSubtitle() {
    final self = SajuChart.of(_profile).self;
    return tr('{gan}{ohaeng} 일간 · 네 기둥과 오행', {
      'gan': self.label,
      'ohaeng': self.ohaeng.label,
    });
  }

  /// 내 띠의 오늘 순위를 미리 보여준다. 순위가 궁금해서 눌리는 항목이라
  /// "띠별 운세 보기"보다 이쪽이 훨씬 많이 열린다.
  String _zodiacSubtitle() {
    // 순위표 이름(SignFortune.label)과 같은 말로 찾는다.
    final animal = _profile.animalZhi.animal;
    final rank = ZodiacEngine.boardOf(
      SignKind.animal,
      Today.instance.date,
    ).rankOf(tr('{animal}띠', {'animal': animal}));
    return tr('{animal}띠 오늘 {rank}위 · 12개 순위 보기', {
      'animal': animal,
      'rank': rank,
    });
  }

  String _compatSubtitle() {
    final recent = Prefs.instance.partners;
    if (recent.isEmpty) return tr('상대 생년월일로 오행·띠 관계 계산');
    final name = recent.first.name.trim();
    return name.isEmpty
        ? tr('최근 본 상대 다시 보기')
        : tr('{name}님과 다시 보기', {'name': name});
  }

  String _recordSubtitle() {
    final stats = RecordStore.instance.stats;
    if (stats.recordedDays == 0) return tr('운세가 맞았는지 기록해보세요');
    if (stats.hitPercent != null) {
      return tr('{days}일 기록 · 내 평가 일치도 {percent}%', {
        'days': stats.recordedDays,
        'percent': stats.hitPercent,
      });
    }
    return tr('{days}일 기록했어요', {'days': stats.recordedDays});
  }

  String _weekday(DateTime d) => [
    tr('월요일'),
    tr('화요일'),
    tr('수요일'),
    tr('목요일'),
    tr('금요일'),
    tr('토요일'),
    tr('일요일'),
  ][d.weekday - 1];
}

/// 별도 카드 대신 작은 탐색 버튼으로, 운세 결과의 시각적 우선순위를 유지한다.
class _HomeShortcut extends StatelessWidget {
  const _HomeShortcut({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.goldSoft,
        backgroundColor: AppTheme.inkSoft,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: Sp.md),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
    ),
  );
}

/// 리워드 광고 유도 카드. 여기서는 광고를 틀지 않고 상세 화면으로 보낸다.
///
/// 문구가 매출을 결정한다. 얻는 것을 앞에 놓고, 광고는 수단으로 뒤에 붙인다 —
/// 광고 시청이 필요하다는 사실과 해제 범위를 분명하게 안내한다.
class _UnlockCard extends StatelessWidget {
  const _UnlockCard({required this.date, required this.onOpen});

  final DateTime date;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: InvitePass.instance,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final unlocked = Prefs.instance.isUnlocked(Prefs.featureDetail, date);
    final passDay = Prefs.instance.passCovers(date)
        ? Prefs.instance.passLastDay
        : null;

    return AppCard(
      onTap: onOpen,
      gradient: true,
      accent: true,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Sp.sm,
                  runSpacing: Sp.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      unlocked ? tr('상세 운세 보기') : tr('오늘의 상세 운세'),
                      style: t.titleSmall,
                    ),
                    if (passDay != null)
                      Pill(tr('🎟 초대 이용권'), color: AppTheme.goldSoft)
                    else if (unlocked)
                      Pill(tr('열림'), color: AppTheme.tierGood),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  passDay != null
                      ? tr(
                          '상황별 가이드 · 오늘의 사람 · 작은 미션 · 내일 미리보기\n'
                          '{until}까지 광고 없이 열려요',
                          {'until': passUntilLabel(passDay)},
                        )
                      : unlocked
                      ? tr('상황별 가이드 · 오늘의 사람 · 작은 미션 · 내일 미리보기')
                      : tr(
                          '상황별 가이드 · 오늘의 사람 · 작은 미션 · 내일 미리보기\n'
                          '광고 후 이 해설을 오늘 자정까지 볼 수 있어요',
                        ),
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: Sp.lg),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppTheme.gold,
              borderRadius: BorderRadius.circular(Rad.inner),
            ),
            child: Icon(
              unlocked ? Icons.arrow_forward_rounded : Icons.play_arrow_rounded,
              color: AppTheme.ink,
              size: 24,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category});
  final CategoryFortune category;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = AppTheme.tierColor(category.score);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(category.kind.emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: Sp.sm),
              Text(category.kind.label, style: t.titleSmall),
              const Spacer(),
              Text(
                '${category.score}',
                style: t.titleMedium?.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: Sp.lg),
          // 점수 바 — 숫자만 있으면 비교가 안 되고, 바가 있으면 한눈에 들어온다
          _ScoreBar(score: category.score, color: color),
          const SizedBox(height: Sp.lg),
          Text(category.text, style: t.bodyMedium),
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
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _LuckyItem(
                  label: tr('색'),
                  value: lucky.color.name,
                  swatch: Color(lucky.color.hex),
                ),
              ),
              Expanded(
                child: _LuckyItem(label: tr('숫자'), value: '${lucky.number}'),
              ),
              Expanded(
                child: _LuckyItem(label: tr('방향'), value: lucky.direction),
              ),
            ],
          ),
          const SizedBox(height: Sp.xl),
          Row(
            children: [
              Expanded(
                child: _LuckyItem(label: tr('아이템'), value: lucky.item),
              ),
              Expanded(
                child: _LuckyItem(label: tr('음식'), value: lucky.food),
              ),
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
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.labelMedium),
        const SizedBox(height: 6),
        Row(
          children: [
            if (swatch != null) ...[
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: t.titleSmall,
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
    final t = Theme.of(context).textTheme;
    final d = fortune.date;

    if (answered) {
      return AppCard(accent: true, onTap: onOpenRecords, child: _Answered());
    }

    return AppCard(
      accent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('어제 운세는 어땠나요?'), style: t.titleSmall),
          const SizedBox(height: Sp.sm),
          Text(
            tr('{m}월 {d}일 · {score}점 · "{headline}"', {
              'm': d.month,
              'd': d.day,
              'score': fortune.total,
              'headline': fortune.headline,
            }),
            style: t.bodySmall,
          ),
          const SizedBox(height: Sp.lg),
          HitChips(onSelect: onAnswer),
        ],
      ),
    );
  }
}

class _Answered extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final stats = RecordStore.instance.stats;
    final remaining = RecordStats.minRatedDays - stats.ratedDays;

    return Row(
      children: [
        const Icon(Icons.check_circle_rounded, color: AppTheme.gold, size: 22),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Text(
            stats.hitPercent != null
                ? tr('기록했어요 · 나의 적중률 {percent}%', {'percent': stats.hitPercent})
                : tr('기록했어요 · {n}일 더 쌓으면 적중률이 나와요', {'n': remaining}),
            style: t.titleSmall,
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: AppTheme.textDim),
      ],
    );
  }
}

/// 다온의 포즈는 총운 등급을 따른다. 주의인 날에도 걱정하는 얼굴 대신 응원한다.
MascotPose _daonPoseOf(FortuneTier tier) => switch (tier) {
  FortuneTier.great => MascotPose.daonCelebrate,
  FortuneTier.good => MascotPose.daonGood,
  FortuneTier.fair => MascotPose.daonScroll,
  FortuneTier.caution => MascotPose.daonCheer,
};
