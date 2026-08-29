import 'package:flutter/material.dart';

import '../core/day_key.dart';
import '../core/record_store.dart';
import '../core/seed.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/day_record.dart';
import '../data/fortune.dart';
import '../data/fortune_engine.dart';
import '../data/profile.dart';
import '../data/record_stats.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/diary_sheet.dart';
import '../widgets/hit_chips.dart';

/// 내 운세 기록.
///
/// 이 앱을 다른 운세 앱과 구분 짓는 화면이다. 경쟁 앱은 "오늘"만 보여주고
/// 잊는다. 기록이 쌓이면 앱을 지우기 어려워지고, "어제 것 확인하기"가 내일
/// 다시 열 이유가 된다.
///
/// **광고를 걸지 않는다.** 사용자 본인이 남긴 기록을 보려고 영상을 봐야 하면
/// 그 순간 리텐션 장치가 아니라 통행료가 된다.
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key, required this.profile});

  final Profile profile;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  static const _engine = FortuneEngine();

  /// 최근 며칠까지 되짚어 보여줄지. 기록이 없는 날도 보여줘야 지난 날에
  /// 일기를 채워 넣을 수 있다.
  static const _recentDays = 30;

  late List<String> _keys = _buildKeys();

  List<String> _buildKeys() {
    final today = Today.instance.date;
    final keys = <String>{
      for (var i = 0; i < _recentDays; i++)
        dayKey(today.subtract(Duration(days: i))),
      // 30일보다 오래된 기록도 남아 있으면 계속 볼 수 있게 한다
      ...RecordStore.instance.recentDescending().map((r) => r.key),
    }.toList();
    keys.sort((a, b) => b.compareTo(a));
    return keys;
  }

  Future<void> _editDiary(String key) async {
    final record = RecordStore.instance.get(key);
    final date = parseDayKey(key);
    final text = await showDiarySheet(
      context,
      title: date == null ? '한 줄 기록' : '${date.month}월 ${date.day}일 한 줄 기록',
      initial: record?.diary,
    );
    if (text == null) return;
    await RecordStore.instance.setDiary(key, text, total: _totalOf(key));
    if (mounted) setState(() => _keys = _buildKeys());
  }

  Future<void> _setHit(String key, Hit hit) async {
    await RecordStore.instance.setHit(key, hit, total: _totalOf(key));
    if (mounted) setState(() {});
  }

  /// 그날 총운. 순수 함수라 저장 없이 다시 만들어진다.
  int _totalOf(String key) {
    final date = parseDayKey(key);
    if (date == null) return 0;
    return _engine.generate(widget.profile, date).total;
  }

  @override
  Widget build(BuildContext context) {
    final stats = RecordStore.instance.stats;

    return Scaffold(
      appBar: AppBar(
        title: const Text('내 운세 기록'),
        leading: const BackButton(color: AppTheme.textDim),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                itemCount: _keys.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return _StatsHeader(stats: stats);
                  final key = _keys[index - 1];
                  return _DayRow(
                    fortune: _engine.generate(widget.profile, parseDayKey(key)!),
                    record: RecordStore.instance.get(key),
                    isToday: key == Today.instance.key,
                    onDiary: () => _editDiary(key),
                    onHit: (hit) => _setHit(key, hit),
                  );
                },
              ),
            ),
            const BannerAdSlot(),
          ],
        ),
      ),
    );
  }
}

class _StatsHeader extends StatelessWidget {
  const _StatsHeader({required this.stats});
  final RecordStats stats;

  @override
  Widget build(BuildContext context) {
    final remaining = RecordStats.minRatedDays - stats.ratedDays;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 22),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF2E2A5C), Color(0xFF3E3468)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Stat(
                label: '기록한 날',
                value: '${stats.recordedDays}일',
              ),
              _Stat(
                label: '적중률',
                // 표본이 적을 때 "100%"를 띄우면 앱 전체가 우스워진다.
                value: stats.hitPercent == null ? '—' : '${stats.hitPercent}%',
              ),
              _Stat(
                label: '평균 총운',
                value: stats.averageTotal == null
                    ? '—'
                    : '${stats.averageTotal!.round()}점',
              ),
            ],
          ),
          if (stats.hitPercent == null) ...[
            const SizedBox(height: 16),
            Text(
              stats.ratedDays == 0
                  ? '운세가 맞았는지 답해두면 나만의 적중률이 쌓입니다.'
                  : '$remaining일 더 기록하면 적중률이 나와요.',
              style: const TextStyle(
                color: AppTheme.textDim,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.text,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: AppTheme.textDim, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.fortune,
    required this.record,
    required this.isToday,
    required this.onDiary,
    required this.onHit,
  });

  final DailyFortune fortune;
  final DayRecord? record;
  final bool isToday;
  final VoidCallback onDiary;
  final ValueChanged<Hit> onHit;

  @override
  Widget build(BuildContext context) {
    final d = fortune.date;
    final tier = FortuneTier.of(fortune.total);
    final diary = record?.diary;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.inkSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${d.month}월 ${d.day}일',
                style: const TextStyle(
                  color: AppTheme.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (isToday) ...[
                const SizedBox(width: 6),
                const Text(
                  '오늘',
                  style: TextStyle(color: AppTheme.gold, fontSize: 11),
                ),
              ],
              const SizedBox(width: 10),
              Text(
                '${fortune.total}점 · ${tier.label}',
                style: TextStyle(
                  color: AppTheme.tierColor(fortune.total),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (record?.hit != null) HitBadge(hit: record!.hit!),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            fortune.headline,
            style: const TextStyle(color: AppTheme.textDim, fontSize: 13),
          ),

          // 오늘 운세는 아직 결과를 알 수 없으니 적중을 묻지 않는다.
          if (!isToday && record?.hit == null) ...[
            const SizedBox(height: 12),
            HitChips(onSelect: onHit),
          ],

          const SizedBox(height: 12),
          InkWell(
            onTap: onDiary,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    diary == null ? Icons.add_rounded : Icons.edit_note_rounded,
                    size: 17,
                    color: AppTheme.textDim,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      diary ?? '한 줄 기록 남기기',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: diary == null ? AppTheme.textDim : AppTheme.text,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
