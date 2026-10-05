import 'package:flutter/material.dart';

import '../core/day_key.dart';
import '../core/lang.dart';
import '../core/record_store.dart';
import '../core/theme.dart';
import '../core/today.dart';
import '../data/day_record.dart';
import '../data/fortune_engine.dart';
import '../data/profile.dart';
import '../data/record_stats.dart';
import '../widgets/banner_ad_slot.dart';
import '../widgets/diary_sheet.dart';
import '../widgets/mascot.dart';
import '../widgets/record_export.dart';
import '../widgets/ui.dart';

/// User-authored history. Missing historical scores are not reconstructed.
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key, required this.profile});
  final Profile profile;
  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  late RecordStore _store;
  final _search = TextEditingController();
  bool _editing = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _store = RecordStore.instance;
    _store.changes.addListener(_reload);
  }

  @override
  void didUpdateWidget(RecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(_store, RecordStore.instance)) {
      _store.changes.removeListener(_reload);
      _store = RecordStore.instance;
      _store.changes.addListener(_reload);
      _search.clear();
    }
  }

  @override
  void dispose() {
    _store.changes.removeListener(_reload);
    _search.dispose();
    super.dispose();
  }

  bool get _current => mounted && identical(_store, RecordStore.current);
  void _reload() {
    if (_current) setState(() {});
  }

  Future<void> _editDiary(String key) async {
    if (_editing || !_current) return;
    final store = _store;
    final record = store.get(key);
    final date = parseDayKey(key)!;
    final total = record != null
        ? record.total
        : (key == Today.instance.key
            ? const FortuneEngine()
                .generate(widget.profile, Today.instance.date)
                .total
            : null);
    setState(() => _editing = true);
    try {
      await showDiarySheet(context,
          title: tr('{m}월 {d}일 한 줄 기록', {'m': date.month, 'd': date.day}),
          initial: record?.diary, onSave: (text) async {
        if (record == null && text.trim().isEmpty) return;
        await store.setDiary(key, text, total: total);
      });
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  Future<void> _pickDate() async {
    if (_editing || !_current) return;
    final store = _store;
    final dates = store.recentDescending();
    final oldest = dates.isEmpty ? DateTime(1900) : dates.last.date!;
    DateTime? picked;
    setState(() => _editing = true);
    try {
      picked = await showDatePicker(
          context: context,
          initialDate: Today.instance.date,
          firstDate: oldest.isBefore(DateTime(1900)) ? oldest : DateTime(1900),
          lastDate: Today.instance.date,
          helpText: tr('기록할 날짜'));
    } finally {
      if (mounted) setState(() => _editing = false);
    }
    if (picked != null && _current && identical(store, _store)) {
      await _editDiary(dayKey(picked));
    }
  }

  Future<void> _editHit(DayRecord record) async {
    if (_editing || !_current) return;
    final store = _store;
    setState(() => _editing = true);
    try {
      final result = await showDialog<String>(
          context: context,
          builder: (dialog) => SimpleDialog(
                title: Text(tr('운세와 하루가 얼마나 비슷했나요?')),
                children: [
                  for (final hit in Hit.values)
                    ListTile(
                        title: Text(hit.label),
                        selected: hit == record.hit,
                        trailing:
                            hit == record.hit ? const Icon(Icons.check) : null,
                        onTap: () => Navigator.pop(dialog, hit.name)),
                  if (record.hit != null)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(dialog, 'clear'),
                        child: Text(tr('평가 지우기'))),
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(dialog),
                      child: Text(tr('취소'))),
                ],
              ));
      if (result == null || !_current || !identical(store, _store)) return;
      await store.setHit(
          record.key, result == 'clear' ? null : Hit.values.byName(result));
    } catch (_) {
      if (mounted && _current && identical(store, _store)) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('기록을 저장하지 못했습니다. 다시 시도해 주세요.'))));
      }
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  Future<void> _export() async {
    if (_exporting || _editing || !_current) return;
    setState(() => _exporting = true);
    try {
      await showRecordExport(context, store: _store);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final records = _store.recentDescending().where((r) => !r.isEmpty).toList();
    final query = _search.text.trim().toLowerCase();
    final visible = records
        .where((r) => '${r.diary ?? ''} ${r.hit?.label ?? ''}'
            .toLowerCase()
            .contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr('내 운세 기록')), actions: [
        IconButton(
            tooltip: tr('기록 내보내기'),
            icon: const Icon(Icons.file_download_outlined),
            onPressed: _store.hasExportData && !_editing && !_exporting
                ? _export
                : null),
      ]),
      body: SafeArea(
          bottom: false,
          child: Column(children: [
            Expanded(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: ListView(
                          padding: Sp.pageInsets,
                          children: [
                            Text(
                                _store.ownerUid == null
                                    ? tr('로그인하지 않은 상태의 기기 기록이에요.')
                                    : tr('현재 계정의 이 기기에 저장된 기록이에요.'),
                                style: t.bodySmall),
                            const SizedBox(height: Sp.lg),
                            FilledButton.icon(
                                onPressed: _editing
                                    ? null
                                    : () => _editDiary(Today.instance.key),
                                icon: const Icon(Icons.edit_note),
                                label: Text(
                                    _store.get(Today.instance.key)?.diary ==
                                            null
                                        ? tr('오늘 기록하기')
                                        : tr('오늘 기록 수정'))),
                            Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                    onPressed: _editing ? null : _pickDate,
                                    icon: const Icon(
                                        Icons.calendar_today_outlined,
                                        size: 18),
                                    label: Text(tr('다른 날짜 기록')))),
                            if (_store.hadCorruption)
                              Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: Sp.md),
                                  child: Text(
                                      _store.recoveryNotice
                                          ? tr('일부 기록을 읽지 못했습니다. 읽지 못한 원본은 보관되어 있습니다. JSON으로 내보내면 함께 보관할 수 있어요.')
                                          : tr('일부 기록을 읽지 못했습니다. 원본을 안전하게 보관하지 못해 저장을 중단했습니다. JSON 내보내기를 시도하거나 문의해 주세요.'),
                                      style: t.bodySmall)),
                            const SizedBox(height: Sp.lg),
                            if (records.isEmpty) ...[
                              MascotState(
                                pose: MascotPose.chorongSleepy,
                                title: tr('아직 남긴 기록이 없어요'),
                                body: tr('오늘의 한 줄을 적거나, 기록할 날짜를 선택해 보세요.\n'
                                    '쌓일수록 운세가 얼마나 맞았는지 보여 드릴게요.'),
                                center: false,
                                height: 112,
                              ),
                            ] else ...[
                              TextField(
                                  controller: _search,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                      labelText: tr('기록 검색'),
                                      hintText: tr('일기 내용 또는 평가'),
                                      prefixIcon: const Icon(Icons.search))),
                              const SizedBox(height: Sp.xl),
                              SectionHeader(tr('남긴 기록'),
                                  subtitle: tr('{n}일', {'n': visible.length})),
                              if (visible.isEmpty)
                                Text(tr('검색 결과가 없어요.'), style: t.bodyMedium),
                              for (final record in visible)
                                _DayRow(
                                    record: record,
                                    onDiary: _editing
                                        ? null
                                        : () => _editDiary(record.key),
                                    onHit: _editing ||
                                            record.date!
                                                .isAfter(Today.instance.date)
                                        ? null
                                        : () => _editHit(record)),
                            ],
                            const SizedBox(height: Sp.section),
                            _StatsHeader(stats: _store.stats),
                          ],
                        )))),
            const BannerAdSlot(),
          ])),
    );
  }
}

class _StatsHeader extends StatelessWidget {
  const _StatsHeader({required this.stats});
  final RecordStats stats;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(tr('기록 통계'), style: t.titleMedium)),
        IconButton(
            tooltip: tr('통계 계산 방식'),
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
                context: context,
                builder: (dialog) => AlertDialog(
                      scrollable: true,
                      title: Text(tr('통계 계산 방식')),
                      content: Text(tr('기록한 날: 일기·평가·작은 미션 중 하나라도 남긴 날짜 수예요.\n\n'
                          '내 평가 일치도: 맞았어요 1점, 비슷했어요 0.5점, 아니에요 0점의 평균을 백분율로 표시해요. 3일 이상 평가하면 보여요.\n\n'
                          '평균 점수: 남긴 기록 중 저장된 총운 점수가 있는 날만 평균을 내요. 없는 과거 점수는 다시 만들지 않아요.\n\n'
                          '검색과 관계없이 전체 기록을 기준으로 하며, 운세의 예측 정확도를 검증한 통계는 아니에요.')),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dialog),
                            child: Text(tr('확인')))
                      ],
                    ))),
      ]),
      const SizedBox(height: Sp.md),
      LayoutBuilder(builder: (context, constraints) {
        final vertical = constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(16) > 22;
        return Wrap(spacing: 12, runSpacing: 16, children: [
          for (final entry in [
            (tr('기록한 날'), tr('{n}일', {'n': stats.recordedDays})),
            (
              tr('내 평가 일치도'),
              stats.hitPercent == null
                  ? tr('아직 없음')
                  : tr('{n}%', {'n': stats.hitPercent})
            ),
            (
              tr('평균 점수'),
              stats.averageTotal == null
                  ? tr('아직 없음')
                  : tr('{n}점', {'n': stats.averageTotal!.round()})
            ),
          ])
            SizedBox(
                width: vertical
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 24) / 3,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.$2, style: t.titleMedium),
                      const SizedBox(height: 4),
                      Text(entry.$1, style: t.labelMedium),
                    ])),
        ]);
      }),
      const SizedBox(height: Sp.md),
      Text(tr('{n}일 평가 · 직접 남긴 평가를 기준으로 해요.', {'n': stats.ratedDays}), style: t.bodySmall),
      if (stats.ratedDays < RecordStats.minRatedDays)
        Text(
            tr('{n}일 더 평가하면 일치도를 볼 수 있어요.',
                {'n': RecordStats.minRatedDays - stats.ratedDays}),
            style: t.bodySmall),
    ]));
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.record, this.onDiary, this.onHit});
  final DayRecord record;
  final VoidCallback? onDiary, onHit;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final date = record.date!;
    final total = record.total;
    return Padding(
        padding: const EdgeInsets.only(bottom: Sp.md),
        child: AppCard(
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                      date.year == Today.instance.date.year
                          ? tr('{m}월 {d}일', {'m': date.month, 'd': date.day})
                          : tr('{y}년 {m}월 {d}일',
                              {'y': date.year, 'm': date.month, 'd': date.day}),
                      style: t.titleSmall),
                  if (record.key == Today.instance.key) Pill(tr('오늘')),
                  Text(total == null ? tr('저장된 점수 없음') : tr('저장된 총운 {n}점', {'n': total}),
                      style: t.labelMedium),
                  if (record.missions.isNotEmpty)
                    Pill(
                        tr('미션 {done}/{total}', {
                          'done': record.missions.length,
                          'total': DayRecord.missionCount
                        }),
                        color: AppTheme.goldSoft),
                ]),
            const SizedBox(height: Sp.md),
            Semantics(
                button: true,
                child: InkWell(
                    onTap: onDiary,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(record.diary ?? tr('일기는 남기지 않았어요.'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: t.bodyLarge)))),
            Wrap(spacing: 12, children: [
              TextButton.icon(
                  onPressed: onDiary,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(tr('기록 수정'))),
              TextButton(
                  onPressed: onHit,
                  child: Text(record.hit == null
                      ? tr('평가하기')
                      : tr('{hit} · 평가 수정', {'hit': record.hit!.label}))),
            ]),
          ],
        )));
  }
}
