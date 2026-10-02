import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/day_key.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/record_stats.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'record_test_support.dart';

DayRecord _rec(String key, {Hit? hit, String? diary, int? total}) =>
    DayRecord(key: key, hit: hit, diary: diary, total: total);

void main() {
  group('RecordStats — 순수 계산', () {
    test('기록이 없으면 0이고 나누기도 하지 않는다', () {
      final s = RecordStats.of(const []);
      expect(s.recordedDays, 0);
      expect(s.ratedDays, 0);
      expect(s.hitRate, isNull);
      expect(s.averageTotal, isNull);
      expect(s.hitPercent, isNull);
    });

    test('표본 3일 미만이면 적중률을 내지 않는다', () {
      expect(RecordStats.of([_rec('20260801', hit: Hit.yes)]).hitRate, isNull);
      expect(
        RecordStats.of([
          _rec('20260801', hit: Hit.yes),
          _rec('20260802', hit: Hit.yes),
        ]).hitRate,
        isNull,
      );
      expect(
        RecordStats.of([
          _rec('20260801', hit: Hit.yes),
          _rec('20260802', hit: Hit.yes),
          _rec('20260803', hit: Hit.yes),
        ]).hitRate,
        1.0,
      );
    });

    test('"비슷했어요"는 절반으로 센다', () {
      final s = RecordStats.of([
        _rec('20260801', hit: Hit.yes),
        _rec('20260802', hit: Hit.so),
        _rec('20260803', hit: Hit.no),
        _rec('20260804', hit: Hit.no),
      ]);
      expect(s.hitRate, closeTo(1.5 / 4, 1e-9));
      expect(s.hitPercent, 38);
    });

    test('일기만 쓴 날은 기록일에는 들어가고 적중률 표본에는 안 들어간다', () {
      final s = RecordStats.of([
        _rec('20260801', diary: '비가 왔다'),
        _rec('20260802', hit: Hit.yes),
      ]);
      expect(s.recordedDays, 2);
      expect(s.diaryDays, 1);
      expect(s.ratedDays, 1);
    });

    test('평균 총운은 점수가 있는 날만 센다', () {
      final s = RecordStats.of([
        _rec('20260801', hit: Hit.yes, total: 80),
        _rec('20260802', hit: Hit.no, total: 60),
        _rec('20260803', hit: Hit.so),
      ]);
      expect(s.averageTotal, 70);
    });
  });

  group('DayRecord 직렬화', () {
    test('왕복해도 같다', () {
      final r = _rec('20260822', hit: Hit.so, diary: '괜찮은 하루', total: 71);
      final back = DayRecord.fromJson(r.key, r.toJson());
      expect(back.key, r.key);
      expect(back.hit, r.hit);
      expect(back.diary, r.diary);
      expect(back.total, r.total);
    });

    test('빈 값은 저장하지 않는다', () {
      expect(_rec('20260822').toJson(), isEmpty);
      expect(_rec('20260822', diary: '').toJson(), isEmpty);
    });

    test('모르는 hit 값은 원본 보존을 위해 파싱을 거부한다', () {
      expect(() => DayRecord.fromJson('20260822', {'h': 'maybe'}),
          throwsFormatException);
    });

    test('작은 미션은 번호만 정렬해서 저장하고 되읽는다', () {
      const r = DayRecord(key: '20260822', missions: {2, 0});
      expect(r.toJson(), {'m': [0, 2]});
      expect(DayRecord.fromJson(r.key, r.toJson()).missions, {0, 2});
      expect(const DayRecord(key: '20260822').toJson(), isEmpty);
      expect(r.isEmpty, isFalse);
    });

    test('범위를 벗어난 미션 번호는 파싱을 거부한다', () {
      for (final bad in [
        [3],
        [-1],
        ['0'],
        0,
      ]) {
        expect(
          () => DayRecord.fromJson('20260822', {'m': bad}),
          throwsFormatException,
          reason: '$bad',
        );
      }
    });

    test('미션만 한 날도 기록한 날로 센다', () {
      final s = RecordStats.of([
        const DayRecord(key: '20260801', missions: {1}),
      ]);
      expect(s.recordedDays, 1);
      expect(s.ratedDays, 0);
    });

    test('date는 키를 되돌린다', () {
      expect(_rec('20260822').date, DateTime(2026, 8, 22));
    });
  });

  group('RecordStore — 저장', () {
    late RecordPreferencesFake fake;
    setUp(() async {
      fake = RecordPreferencesFake({})..install();
      await RecordStore.init();
    });

    test('적중 답과 일기가 저장되고 다시 읽힌다', () async {
      await RecordStore.instance.setHit('20260821', Hit.yes, total: 82);
      await RecordStore.instance.setDiary('20260821', '면접이 잘 됐다');

      fake.install(); // 새 플러그인 인스턴스에서 디스크 내용을 다시 읽는다.
      await RecordStore.init();
      final r = RecordStore.instance.get('20260821');
      expect(r!.hit, Hit.yes);
      expect(r.diary, '면접이 잘 됐다');
      expect(r.total, 82);
    });

    test('일기를 저장할 때 적중 답이 지워지지 않는다', () async {
      await RecordStore.instance.setHit('20260821', Hit.no);
      await RecordStore.instance.setDiary('20260821', '별일 없었다');
      expect(RecordStore.instance.get('20260821')!.hit, Hit.no);
    });

    test('작은 미션 체크가 저장되고 적중 답·일기와 서로 지우지 않는다', () async {
      final store = RecordStore.instance;
      await store.setMission('20260821', 2, true, total: 74);
      await store.setHit('20260821', Hit.yes);
      await store.setMission('20260821', 0, true);
      await store.setDiary('20260821', '미션 두 개');
      await store.setMission('20260821', 2, false);

      fake.install();
      await RecordStore.init();
      final r = RecordStore.instance.get('20260821')!;
      expect(r.missions, {0});
      expect(r.hit, Hit.yes);
      expect(r.diary, '미션 두 개');
      expect(r.total, 74);
    });

    test('없는 미션 번호는 저장하지 않는다', () async {
      expect(
        () => RecordStore.instance.setMission('20260821', 3, true),
        throwsRangeError,
      );
      expect(RecordStore.instance.get('20260821'), isNull);
    });

    test('일기는 200자로 자른다', () async {
      await RecordStore.instance.setDiary('20260821', '가' * 500);
      expect(RecordStore.instance.get('20260821')!.diary!.length, 200);
    });

    test('빈 일기는 기록을 지운다', () async {
      await RecordStore.instance.setDiary('20260821', '한 줄');
      await RecordStore.instance.setDiary('20260821', '   ');
      expect(RecordStore.instance.get('20260821'), isNull);
    });

    test('최근 순으로 정렬된다', () async {
      for (final k in ['20260801', '20260901', '20260815']) {
        await RecordStore.instance.setHit(k, Hit.yes);
      }
      expect(
        RecordStore.instance.recentDescending().map((r) => r.key),
        ['20260901', '20260815', '20260801'],
      );
    });

    test('망가진 JSON이 들어 있어도 켜진다', () async {
      SharedPreferences.setMockInitialValues({'records_v1': '{not json'});
      await RecordStore.init();
      expect(RecordStore.instance.recentDescending(), isEmpty);
    });
  });

  group('어제 확인 카드를 띄울 조건', () {
    final today = DateTime(2026, 8, 22);
    final yesterday = dayKey(DateTime(2026, 8, 21));

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await RecordStore.init();
    });

    test('어제 앱을 열었고 아직 답하지 않았으면 묻는다', () {
      expect(
        RecordStore.instance
            .pendingPromptKey(today: today, lastOpenKey: yesterday),
        yesterday,
      );
    });

    test('설치 첫날에는 묻지 않는다', () {
      expect(
        RecordStore.instance.pendingPromptKey(today: today, lastOpenKey: null),
        isNull,
      );
    });

    test('어제 앱을 열지 않았으면 묻지 않는다', () {
      expect(
        RecordStore.instance
            .pendingPromptKey(today: today, lastOpenKey: '20260810'),
        isNull,
      );
    });

    test('오늘 이미 답했으면 다시 묻지 않는다', () async {
      await RecordStore.instance.setHit(yesterday, Hit.so);
      expect(
        RecordStore.instance
            .pendingPromptKey(today: today, lastOpenKey: yesterday),
        isNull,
      );
    });

    test('일기만 썼다면 적중은 아직 묻는다', () async {
      await RecordStore.instance.setDiary(yesterday, '기록만 남김');
      expect(
        RecordStore.instance
            .pendingPromptKey(today: today, lastOpenKey: yesterday),
        yesterday,
      );
    });
  });

  group('잠금 키 이관', () {
    test('기존 unlocked_dates가 상세운세로 옮겨지고 타로와 분리된다', () async {
      SharedPreferences.setMockInitialValues({
        'unlocked_dates': ['20260821', '20260822'],
      });
      await Prefs.init();

      final d = DateTime(2026, 8, 22);
      expect(Prefs.instance.isUnlocked(Prefs.featureDetail, d), isTrue);
      expect(Prefs.instance.isUnlocked(Prefs.featureTarot, d), isFalse);
    });

    test('기능별 잠금이 서로 독립적이다', () async {
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();

      final d = DateTime(2026, 8, 22);
      await Prefs.instance.unlock(Prefs.featureTarot, d);
      expect(Prefs.instance.isUnlocked(Prefs.featureTarot, d), isTrue);
      expect(Prefs.instance.isUnlocked(Prefs.featureDetail, d), isFalse);
      expect(Prefs.instance.isUnlocked(Prefs.featureCompat, d), isFalse);
    });

    test('같은 날 두 번 열어도 목록이 늘지 않고, 14일만 남는다', () async {
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();

      for (var i = 0; i < 20; i++) {
        final d = DateTime(2026, 8, 1).add(Duration(days: i));
        await Prefs.instance.unlock(Prefs.featureDetail, d);
        await Prefs.instance.unlock(Prefs.featureDetail, d);
      }
      // 오래된 6일은 밀려나고 마지막 14일만 남는다
      expect(
        Prefs.instance.isUnlocked(Prefs.featureDetail, DateTime(2026, 8, 6)),
        isFalse,
      );
      expect(
        Prefs.instance.isUnlocked(Prefs.featureDetail, DateTime(2026, 8, 7)),
        isTrue,
      );
      expect(
        Prefs.instance.isUnlocked(Prefs.featureDetail, DateTime(2026, 8, 20)),
        isTrue,
      );
    });
  });

  group('궁합 상대 목록', () {
    Profile who(String name, int y, int m, int d, {int? hour}) => Profile(
          name: name,
          birth: DateTime(y, m, d),
          gender: Gender.unspecified,
          birthHour: hour,
        );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Prefs.init();
    });

    test('처음에는 비어 있다', () {
      expect(Prefs.instance.partners, isEmpty);
    });

    test('저장한 상대가 왕복한다', () async {
      await Prefs.instance.rememberPartner(who('민지', 1990, 1, 15, hour: 9));
      final got = Prefs.instance.partners;
      expect(got.length, 1);
      expect(got.first.name, '민지');
      expect(got.first.birth.dateKey, '19900115');
      expect(got.first.birthHour, 9);
    });

    test('최근 본 상대가 맨 앞에 온다', () async {
      await Prefs.instance.rememberPartner(who('가', 1990, 1, 1));
      await Prefs.instance.rememberPartner(who('나', 1991, 2, 2));
      await Prefs.instance.rememberPartner(who('다', 1992, 3, 3));
      expect(
        Prefs.instance.partners.map((p) => p.name).toList(),
        ['다', '나', '가'],
      );
    });

    test('같은 이름·생일은 중복되지 않고 갱신된다', () async {
      await Prefs.instance.rememberPartner(who('민지', 1990, 1, 15));
      await Prefs.instance.rememberPartner(who('현우', 1988, 5, 5));
      // 시간만 나중에 채워 넣는 흔한 경우
      await Prefs.instance.rememberPartner(who('민지', 1990, 1, 15, hour: 21));

      final got = Prefs.instance.partners;
      expect(got.length, 2);
      expect(got.first.name, '민지');
      expect(got.first.birthHour, 21);
    });

    test('이름이 같아도 생일이 다르면 다른 사람이다', () async {
      await Prefs.instance.rememberPartner(who('민지', 1990, 1, 15));
      await Prefs.instance.rememberPartner(who('민지', 1995, 7, 7));
      expect(Prefs.instance.partners.length, 2);
    });

    test('상한 5명을 넘으면 가장 오래된 상대가 밀려난다', () async {
      for (var i = 1; i <= 8; i++) {
        await Prefs.instance.rememberPartner(who('상대$i', 1990, i, 10));
      }
      final got = Prefs.instance.partners;
      expect(got.length, Prefs.partnerLimit);
      expect(got.first.name, '상대8');
      expect(got.map((p) => p.name), isNot(contains('상대3')));
    });

    test('삭제하면 목록에서 빠진다', () async {
      final target = who('민지', 1990, 1, 15);
      await Prefs.instance.rememberPartner(target);
      await Prefs.instance.rememberPartner(who('현우', 1988, 5, 5));
      // 저장 후 시간을 채운 객체로 지워도 같은 사람으로 인식해야 한다
      await Prefs.instance.forgetPartner(who('민지', 1990, 1, 15, hour: 3));
      expect(Prefs.instance.partners.map((p) => p.name).toList(), ['현우']);
    });

    test('항목 하나가 깨져도 나머지는 살린다', () async {
      SharedPreferences.setMockInitialValues({
        'compat_partners': ['{not json', '{"name":"현우","birth":"1988-05-05T00:00:00.000","gender":"unspecified","birthHour":null,"lunar":false}'],
      });
      await Prefs.init();
      final got = Prefs.instance.partners;
      expect(got.length, 1);
      expect(got.first.name, '현우');
    });
  });
}
