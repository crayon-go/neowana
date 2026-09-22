// Stage 4 only. No app bootstrap, persistence, authentication or advertising.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/relation_role.dart';
import 'package:neowana/data/saju_card.dart';

enum InyeonDirection { directory, briefing }

enum PreviewContent { people, empty, error }

final previewDate = DateTime(2026, 9, 20);
final previewMe = Profile(
  name: '민수',
  birth: DateTime(1993, 2, 14),
  gender: Gender.unspecified,
  birthHour: 9,
);

class PreviewPerson {
  PreviewPerson(this.id, this.profile, {required this.connected})
      : relation = dailyRelationOf(
          me: SajuCard.of(previewMe),
          other: SajuCard.of(profile),
          pairKey: 'design-preview:$id',
          date: previewDate,
        );

  final String id;
  final Profile profile;
  final bool connected;
  final DailyRelation relation;
  String get name => profile.name;
  String get type => connected ? '친구 연결' : '직접 등록';

  // Proposed copy, not a claim about this fictional person's actual character.
  String get summary => switch (relation.sector) {
        RelationSector.benefactor => '의견을 구하며 시작하기',
        RelationSector.nurture => '필요한 도움을 먼저 묻기',
        RelationSector.peer => '서로의 기대를 맞춰보기',
        RelationSector.drive => '의견부터 듣고 결정하기',
        RelationSector.challenge => '다른 관점을 천천히 듣기',
      };

  String get advice => switch (relation.sector) {
        RelationSector.benefactor =>
          '혼자 결정하기 어려운 일이 있다면 의견을 물어보세요. 도움받은 부분에 고마움을 전해도 좋아요.',
        RelationSector.nurture => '바로 해결책을 건네기보다 어떤 도움이 필요한지 먼저 물어보세요.',
        RelationSector.peer =>
          '생각이 같아 보여도 원하는 방식은 다를 수 있어요. 서로 기대하는 것을 한 가지씩 이야기해 보세요.',
        RelationSector.drive =>
          '내 의견을 정하기 전에 상대의 생각을 먼저 들어보세요. 작은 결정부터 함께해 보아도 좋아요.',
        RelationSector.challenge =>
          '의견이 다를 때는 결론을 서두르지 않아도 괜찮아요. 상대가 중요하게 생각하는 이유를 물어보세요.',
      };
}

List<PreviewPerson> samplePeople() => [
      PreviewPerson(
          'seoyeon',
          Profile(
              name: '김서연',
              birth: DateTime(1994, 6, 21),
              gender: Gender.unspecified,
              birthHour: 11),
          connected: true),
      PreviewPerson(
          'subin',
          Profile(
              name: '박수빈',
              birth: DateTime(1995, 12, 5),
              gender: Gender.unspecified,
              birthHour: 18),
          connected: false),
      PreviewPerson(
          'jihun',
          Profile(
              name: '이지훈',
              birth: DateTime(1990, 10, 9),
              gender: Gender.unspecified,
              birthHour: 13),
          connected: true),
      PreviewPerson(
          'doyun',
          Profile(
              name: '한도윤',
              birth: DateTime(1992, 4, 16),
              gender: Gender.unspecified),
          connected: false),
    ];

ThemeData previewTheme(InyeonDirection direction) {
  final dark = direction == InyeonDirection.briefing;
  final scheme = ColorScheme.fromSeed(
    seedColor: dark ? const Color(0xFFDFC698) : const Color(0xFF245E56),
    brightness: dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: dark ? const Color(0xFFDFC698) : const Color(0xFF245E56),
    onPrimary: dark ? const Color(0xFF17222D) : const Color(0xFFFCFDFE),
    surface: dark ? const Color(0xFF17222D) : const Color(0xFFF7F9FA),
    surfaceContainer: dark ? const Color(0xFF22313D) : const Color(0xFFEEF3F4),
    onSurface: dark ? const Color(0xFFF2F5F7) : const Color(0xFF192C36),
    onSurfaceVariant: dark ? const Color(0xFFB5C2CB) : const Color(0xFF526974),
    outline: dark ? const Color(0xFF80939F) : const Color(0xFF768C98),
    outlineVariant: dark ? const Color(0xFF344651) : const Color(0xFFD8E1E5),
  );
  final theme = ThemeData(
      useMaterial3: true, colorScheme: scheme, fontFamily: 'Pretendard');
  return theme.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    textTheme: theme.textTheme.copyWith(
      headlineLarge: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 30,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
          color: scheme.onSurface),
      headlineSmall: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 24,
          height: 1.35,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: scheme.onSurface),
      titleMedium: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 18,
          height: 1.4,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: scheme.onSurface),
      bodyLarge: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 16,
          height: 1.65,
          color: scheme.onSurface),
      bodyMedium: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 15,
          height: 1.5,
          color: scheme.onSurfaceVariant),
      labelMedium: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 13,
          height: 1.5,
          fontWeight: FontWeight.w400,
          color: scheme.onSurfaceVariant),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface),
    ),
    dividerTheme:
        DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(
          fontFamily: 'Pretendard', fontSize: 15, fontWeight: FontWeight.w600),
    )),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      textStyle: const TextStyle(
          fontFamily: 'Pretendard', fontSize: 14, fontWeight: FontWeight.w600),
    )),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainer,
      labelStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
      floatingLabelStyle: TextStyle(color: scheme.primary),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.primary, width: 2)),
    ),
  );
}

class InyeonPreviewApp extends StatelessWidget {
  const InyeonPreviewApp(
      {super.key,
      required this.direction,
      this.content = PreviewContent.people,
      this.people,
      this.textScale = 1});
  final InyeonDirection direction;
  final PreviewContent content;
  final List<PreviewPerson>? people;
  final double textScale;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: previewTheme(direction),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: true),
          child: child!,
        ),
        home: _PeoplePage(
            direction: direction,
            content: content,
            people: people ?? samplePeople()),
      );
}

void previewMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

class _PeoplePage extends StatefulWidget {
  const _PeoplePage(
      {required this.direction, required this.content, required this.people});
  final InyeonDirection direction;
  final PreviewContent content;
  final List<PreviewPerson> people;
  @override
  State<_PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<_PeoplePage> {
  String _query = '';
  bool? _connected;
  bool _retried = false;

  void _open(PreviewPerson person) => Navigator.push(context,
      MaterialPageRoute<void>(builder: (_) => _RelationPage(person: person)));

  Future<void> _add() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
            child: SingleChildScrollView(
                child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('인연 추가', style: Theme.of(sheet).textTheme.headlineSmall),
                const SizedBox(height: 12),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_add_alt_outlined),
                    title: const Text('지인 직접 등록'),
                    subtitle: const Text('상대방의 동의를 받고 정보를 입력해요.'),
                    onTap: () {
                      Navigator.pop(sheet);
                      previewMessage(context, '화면 시안입니다. 실제 정보는 등록하지 않아요.');
                    }),
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link_outlined),
                    title: const Text('초대코드로 연결'),
                    subtitle: const Text('앱을 사용하는 친구와 서로 연결해요.'),
                    onTap: () {
                      Navigator.pop(sheet);
                      previewMessage(context, '화면 시안입니다. 실제 초대나 연결은 실행하지 않아요.');
                    }),
              ]),
        ))),
      );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final all = widget.content == PreviewContent.empty
        ? <PreviewPerson>[]
        : widget.people;
    final visible = all
        .where((p) =>
            (_connected == null || p.connected == _connected) &&
            p.name.contains(_query.trim()))
        .toList();
    final failed = widget.content == PreviewContent.error && !_retried;
    final briefing = widget.direction == InyeonDirection.briefing;
    return Scaffold(
      body: SafeArea(
          bottom: false,
          child: Center(
              child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
                key: const ValueKey('people-scroll'),
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    Expanded(child: Text('인연', style: t.headlineLarge)),
                    FilledButton.icon(
                        onPressed: _add,
                        icon: const Icon(Icons.add, size: 19),
                        label: const Text('추가')),
                  ]),
                  const SizedBox(height: 10),
                  Text('9월 20일 일요일', style: t.bodyMedium),
                  const SizedBox(height: 24),
                  if (briefing && all.isNotEmpty && !failed) ...[
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                          color: colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(16)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('관계 미리보기',
                                style: t.labelMedium
                                    ?.copyWith(color: colors.primary)),
                            const SizedBox(height: 16),
                            Text('${all.first.name}님', style: t.headlineSmall),
                            const SizedBox(height: 6),
                            Text(all.first.summary, style: t.titleMedium),
                            const SizedBox(height: 12),
                            Text(all.first.advice, style: t.bodyMedium),
                            const SizedBox(height: 8),
                            TextButton.icon(
                                onPressed: () => _open(all.first),
                                style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    alignment: Alignment.centerLeft),
                                iconAlignment: IconAlignment.end,
                                icon: const Icon(Icons.arrow_forward, size: 17),
                                label: const Text('관계 해석 보기')),
                          ]),
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (!failed && all.isNotEmpty) ...[
                    TextField(
                        key: const ValueKey('name-search'),
                        onChanged: (value) => setState(() => _query = value),
                        style: t.bodyLarge,
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                            labelText: '이름 검색',
                            prefixIcon: Icon(Icons.search, size: 22))),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final choice in <(String, bool?)>[
                        ('전체 ${all.length}', null),
                        ('친구 연결', true),
                        ('직접 등록', false)
                      ])
                        ChoiceChip(
                            label: Text(choice.$1),
                            selected: _connected == choice.$2,
                            showCheckmark: false,
                            labelStyle: TextStyle(
                                fontSize: 14,
                                color: _connected == choice.$2
                                    ? colors.onPrimary
                                    : colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600),
                            selectedColor: colors.primary,
                            backgroundColor: colors.surface,
                            side: BorderSide(
                                color: _connected == choice.$2
                                    ? colors.primary
                                    : colors.outlineVariant),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                            onSelected: (_) =>
                                setState(() => _connected = choice.$2)),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(child: Text('내 인연', style: t.titleMedium)),
                      TextButton(
                          onPressed: () => showModalBottomSheet<void>(
                              context: context,
                              showDragHandle: true,
                              builder: (sheet) => const SafeArea(
                                      child: SingleChildScrollView(
                                          child: Padding(
                                    padding: EdgeInsets.fromLTRB(24, 8, 24, 32),
                                    child: Text(
                                        '지도는 별도의 보조 보기로 유지하는 안입니다.\n이번 단계에서는 목록과 요약의 구조를 비교합니다. 지도 화면은 아직 변경하지 않았어요.'),
                                  )))),
                          child: const Text('지도로 보기')),
                    ]),
                    const Divider(),
                  ],
                  if (failed)
                    _StateMessage(
                        title: '인연을 불러오지 못했어요',
                        message: '네트워크와 로그인 상태를 확인한 뒤\n다시 시도해 주세요.',
                        action: '다시 시도',
                        onPressed: () => setState(() => _retried = true))
                  else if (all.isEmpty)
                    _StateMessage(
                        title: '첫 인연을 추가해 보세요',
                        message: '지인을 직접 등록하거나\n초대코드로 친구와 연결할 수 있어요.',
                        action: '인연 추가',
                        onPressed: _add)
                  else if (visible.isEmpty)
                    const _StateMessage(
                        title: '검색 결과가 없어요', message: '이름이나 선택한 분류를 확인해 주세요.')
                  else
                    for (final person in visible)
                      _PersonRow(person: person, onTap: () => _open(person)),
                  if (!failed && all.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text('사주 규칙으로 만든 오락용 해석이에요.\n점수는 실제 관계의 가치나 확률을 뜻하지 않아요.',
                        style: t.labelMedium),
                    const SizedBox(height: 8),
                    Text('가상 인물로 구성한 화면 시안입니다.', style: t.labelMedium),
                  ],
                ]),
          ))),
      bottomNavigationBar: const _PreviewNavigation(),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.onTap});
  final PreviewPerson person;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
        button: true,
        child: InkWell(
          key: ValueKey('person-${person.id}'),
          onTap: onTap,
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 19),
              child: Column(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ExcludeSemantics(
                      child: CircleAvatar(
                          radius: 22,
                          backgroundColor: colors.surfaceContainer,
                          foregroundColor: colors.primary,
                          child: Text(person.name.characters.first,
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w600)))),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(person.name, style: t.titleMedium),
                        const SizedBox(height: 5),
                        Text(person.summary, style: t.bodyMedium),
                        const SizedBox(height: 7),
                        Text('${person.type} · 오늘 궁합 ${person.relation.score}점',
                            style: t.labelMedium),
                      ])),
                  const SizedBox(width: 4),
                  Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Icon(Icons.chevron_right,
                          size: 20, color: colors.onSurfaceVariant)),
                ]),
              ])),
        ));
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage(
      {required this.title,
      required this.message,
      this.action,
      this.onPressed});
  final String title;
  final String message;
  final String? action;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(message, style: Theme.of(context).textTheme.bodyLarge),
          if (action != null) ...[
            const SizedBox(height: 24),
            FilledButton(onPressed: onPressed, child: Text(action!))
          ],
        ]),
      );
}

class _PreviewNavigation extends StatelessWidget {
  const _PreviewNavigation();
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
        color: colors.surface,
        child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Divider(),
              Row(children: [
                for (final item in <(String, IconData)>[
                  ('오늘', Icons.wb_sunny_outlined),
                  ('인연', Icons.people_outline),
                  ('기록', Icons.book_outlined)
                ])
                  Expanded(
                      child: Semantics(
                          selected: item.$1 == '인연',
                          child: TextButton(
                            onPressed: () {
                              if (item.$1 != '인연') {
                                previewMessage(
                                    context, '이번 시안에서는 인연 화면만 확인할 수 있어요.');
                              }
                            },
                            style: TextButton.styleFrom(
                                foregroundColor: item.$1 == '인연'
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10)),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(item.$2, size: 23),
                                  const SizedBox(height: 4),
                                  Text(item.$1,
                                      style: const TextStyle(fontSize: 13))
                                ]),
                          ))),
              ]),
            ])));
  }
}

class _RelationPage extends StatelessWidget {
  const _RelationPage({required this.person});
  final PreviewPerson person;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('관계 해석'), actions: [
        IconButton(
            tooltip: '인연 관리',
            icon: const Icon(Icons.more_horiz),
            onPressed: () =>
                previewMessage(context, '화면 시안입니다. 정보 수정이나 연결 해제는 실행하지 않아요.')),
      ]),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
            key: const ValueKey('detail-scroll'),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            children: [
              Text(person.name, style: t.headlineLarge),
              const SizedBox(height: 6),
              Text('${person.type} · 2026년 9월 20일', style: t.bodyMedium),
              const SizedBox(height: 30),
              Text('사주로 살펴본 대화의 관점',
                  style: t.labelMedium?.copyWith(color: colors.primary)),
              const SizedBox(height: 10),
              Text(person.summary, style: t.headlineSmall),
              const SizedBox(height: 14),
              Text(person.advice, style: t.bodyLarge),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(12)),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('오늘 궁합', style: t.bodyMedium),
                      const SizedBox(height: 8),
                      Text.rich(TextSpan(children: [
                        TextSpan(
                            text: '${person.relation.score}',
                            style: t.headlineLarge),
                        TextSpan(text: ' / 100', style: t.bodyMedium),
                      ])),
                      const SizedBox(height: 10),
                      Text('생년 정보와 오늘의 일진을 바탕으로 계산했어요. 실제 관계를 평가하는 점수는 아니에요.',
                          style: t.labelMedium),
                    ]),
              ),
              const SizedBox(height: 16),
              ExpansionTile(
                  key: const ValueKey('score-basis'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 12),
                  title: Text('점수 계산 기준', style: t.titleMedium),
                  subtitle:
                      Text('일간 오행 · 띠 관계 · 오행 보완 · 일진', style: t.labelMedium),
                  children: [
                    for (final factor in person.relation.compat.factors)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(factor.label, style: t.bodyLarge),
                                      const SizedBox(height: 4),
                                      Text(factor.text, style: t.bodyMedium)
                                    ])),
                                const SizedBox(width: 12),
                                Text(
                                    '${factor.delta >= 0 ? '+' : ''}${factor.delta}',
                                    style: t.titleMedium),
                              ])),
                  ]),
              const SizedBox(height: 24),
              Text('두 사람의 상세 해석', style: t.titleMedium),
              const SizedBox(height: 8),
              Text('오행과 띠의 관계를 조금 더 자세히 살펴봐요.', style: t.bodyMedium),
              const SizedBox(height: 16),
              FilledButton(
                  onPressed: () => previewMessage(
                      context, '화면 시안입니다. 실제 광고는 요청하거나 재생하지 않아요.'),
                  child: const Text('광고 후 상세 해석 보기')),
              const SizedBox(height: 24),
              Text('화면 시안 · 가상 인물과 문구 초안입니다.\n점수와 계산 항목은 기존 계산기로 만든 예시예요.',
                  style: t.labelMedium),
            ]),
      ))),
    );
  }
}
