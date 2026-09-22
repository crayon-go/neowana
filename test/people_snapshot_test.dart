import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/contact_repo.dart';
import 'package:neowana/data/remote/people_snapshot.dart';

// ignore: subtype_of_sealed_class
class _Doc implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _Doc(this.id, this.raw);
  @override
  final String id;
  final Map<String, dynamic> raw;
  @override
  Map<String, dynamic> data() => raw;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Metadata implements SnapshotMetadata {
  _Metadata(this.isFromCache, this.hasPendingWrites);
  @override
  final bool isFromCache;
  @override
  final bool hasPendingWrites;
}

// ignore: subtype_of_sealed_class
class _Snapshot implements QuerySnapshot<Map<String, dynamic>> {
  _Snapshot(Map<String, Map<String, dynamic>> raw,
      {bool cache = false, bool pending = false})
      : docs = [for (final entry in raw.entries) _Doc(entry.key, entry.value)],
        metadata = _Metadata(cache, pending);
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  @override
  final SnapshotMetadata metadata;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _profile() => {
      'name': 'Person',
      'birth': '2000-01-01',
      'gender': 'unspecified',
    };

Map<String, dynamic> _link() => {
      'name': 'Person',
      'card': {
        'name': 'Person',
        'gan': 0,
        'yearZhi': 0,
        'elements': [2, 1, 1, 1, 1],
      },
    };

Map<String, dynamic> _tombstone() => {
      'contactVersion': 2,
      'mutationId': 'remove-operation',
      'creationId': 'deleted',
      'contactDeleted': true,
      'deletedAt': Timestamp(123, 456),
    };

void main() {
  test('blocked recovery does not block a safe explicit deletion', () {
    for (final recovery in <Object?>[
      null,
      <String, dynamic>{'unexpected': true},
      [
        for (var i = 0; i < 3; i++) {'name': 'old-$i'}
      ],
    ]) {
      final raw = {
        ..._profile(),
        'birth': 'not-a-date',
        'contactRecovery': recovery
      };
      final issue = PeopleSnapshot.fromContacts(_Snapshot({'contact': raw}))
          .issues
          .single;
      expect(issue.canRepair, isFalse);
      expect(issue.canDelete, isTrue);
      expect(issue.raw, raw);
    }
  });

  test('legacy parser keeps absent fields and calendar-invalid recovery drafts',
      () {
    final raw = {..._profile(), 'birth': '2001-02-29'};
    final contact = ManualContact.fromDoc(_Doc('legacy', raw))!;
    expect(contact.version, 0);
    expect(contact.profile.isValid, isFalse);
    expect(contact.profile.birth.day, 29);
    expect(contact.raw, raw);
    expect(contact.raw!.containsKey('lunar'), isFalse);
    raw['name'] = 'Changed';
    expect(contact.raw!['name'], 'Person');
    expect(() => contact.raw!['name'] = 'Mutated', throwsUnsupportedError);

    final report = PeopleSnapshot.fromContacts(_Snapshot({'legacy': raw}));
    expect(report.items, isEmpty);
    final issue = report.issues.single;
    expect(issue.id, 'legacy');
    expect(issue.kind, PersonReadKind.contact);
    expect(issue.version, 0);
    expect(issue.draft!.birth.day, 29);
    expect(issue.canRepair, isTrue);
    expect(issue.canDelete, isTrue);
  });

  for (final version in [0, 1, 73]) {
    test('valid integer contactVersion $version reaches the CAS base', () {
      final raw = {..._profile(), 'contactVersion': version};
      final report = PeopleSnapshot.fromContacts(_Snapshot({'contact': raw}));
      expect(report.items.single.version, version);
      expect(report.items.single.raw, raw);
      expect(report.issues, isEmpty);
    });
  }

  for (final version in [null, -1, 1.0, '1', true]) {
    test('present invalid version $version is an immutable unrepairable issue',
        () {
      final raw = {..._profile(), 'contactVersion': version};
      expect(ManualContact.fromDoc(_Doc('contact', raw)), isNull);
      final report = PeopleSnapshot.fromContacts(_Snapshot({'contact': raw}));
      expect(report.items, isEmpty);
      final issue = report.issues.single;
      expect(issue.version, isNull);
      expect(issue.raw, raw);
      expect(issue.draft, isNotNull);
      expect(issue.canRepair, isFalse);
      expect(issue.canDelete, isFalse);
    });
  }

  test('valid tombstones alone disappear without counting as people or issues',
      () {
    for (final creation in ['deleted', null]) {
      final raw = {..._tombstone(), 'creationId': creation};
      final report = PeopleSnapshot.fromContacts(_Snapshot({
        'legacy': _profile(),
        'bad': {..._profile(), 'birth': '2000-13-01'},
        'deleted': raw,
      }));
      expect(report.items.map((item) => item.id), ['legacy']);
      expect(report.issues.map((issue) => issue.id), ['bad']);
      expect(raw, {..._tombstone(), 'creationId': creation});
    }
  });

  final invalidTombstones = <String, Map<String, dynamic>>{
    'PII': {..._tombstone(), ..._profile()},
    'unknown field': {..._tombstone(), 'backup': 'private'},
    'missing version': _tombstone()..remove('contactVersion'),
    'zero version': {..._tombstone(), 'contactVersion': 0},
    'null version': {..._tombstone(), 'contactVersion': null},
    'missing mutation': _tombstone()..remove('mutationId'),
    'empty mutation': {..._tombstone(), 'mutationId': ''},
    'typed mutation': {..._tombstone(), 'mutationId': 12},
    'invalid mutation id': {..._tombstone(), 'mutationId': 'wrong/id'},
    'long mutation': {..._tombstone(), 'mutationId': 'a' * 1501},
    'missing creation': _tombstone()..remove('creationId'),
    'wrong creation': {..._tombstone(), 'creationId': 'someone-else'},
    'typed creation': {..._tombstone(), 'creationId': false},
    'missing stamp': _tombstone()..remove('deletedAt'),
    'null stamp': {..._tombstone(), 'deletedAt': null},
    'string stamp': {..._tombstone(), 'deletedAt': '2000-01-01'},
    'unresolved stamp': {
      ..._tombstone(),
      'deletedAt': FieldValue.serverTimestamp(),
    },
  };
  for (final entry in invalidTombstones.entries) {
    test('malformed tombstone ${entry.key} is never silently hidden', () {
      final report =
          PeopleSnapshot.fromContacts(_Snapshot({'deleted': entry.value}));
      expect(report.items, isEmpty);
      final issue = report.issues.single;
      expect(issue.raw, entry.value);
      expect(issue.canRepair, isFalse);
      expect(issue.canDelete, isFalse);
      expect(() => issue.raw.clear(), throwsUnsupportedError);
    });
  }

  for (final fields in [
    {'contactDeleted': null},
    {'contactDeleted': 'false'},
    {'contactDeleted': 0},
    {'creationId': 'another'},
    {'creationId': false},
  ]) {
    test('unsafe active metadata $fields cannot be repaired or deleted', () {
      final report = PeopleSnapshot.fromContacts(_Snapshot({
        'contact': {..._profile(), ...fields},
      }));
      expect(report.items, isEmpty);
      expect(report.issues.single.canRepair, isFalse);
      expect(report.issues.single.canDelete, isFalse);
    });
  }

  for (final fields in [
    {'birth': '2001-02-29'},
    {'birth': '2000-02-31'},
    {'birth': '2000-13-01'},
    {'birth': '9999-01-01'},
    {'birth': '2000-01-01', 'lunar': true, 'leapMonth': true},
    {'birthHour': 24},
    {'name': 'abcdefghijklmnop'},
  ]) {
    test('invalid calendar/range $fields retains parsed draft in report', () {
      final raw = {..._profile(), ...fields};
      expect(ManualContact.fromDoc(_Doc('contact', raw)), isNotNull);
      final report = PeopleSnapshot.fromContacts(_Snapshot({'contact': raw}));
      expect(report.items, isEmpty);
      expect(report.issues.single.draft!.isValid, isFalse);
      expect(report.issues.single.canRepair, isTrue);
    });
  }

  for (final fields in [
    {'name': 13},
    {'birth': <String>[]},
    {'gender': 'unknown'},
    {'birthHour': '3'},
    {'lunar': null},
    {'leapMonth': 1},
    {'birthTimeNeedsReview': 'false'},
  ]) {
    test('malformed JSON profile $fields has no draft but allows own repair',
        () {
      final raw = {..._profile(), ...fields};
      expect(ManualContact.fromDoc(_Doc('contact', raw)), isNull);
      final issue = PeopleSnapshot.fromContacts(_Snapshot({'contact': raw}))
          .issues
          .single;
      expect(issue.draft, isNull);
      expect(issue.canRepair, isTrue);
      expect(issue.raw, raw);
    });
  }

  test(
      'SDK objects are retained natively but cannot enter selected repair JSON',
      () {
    final stamp = Timestamp(123, 456);
    const point = GeoPoint(1, 2);
    for (final unsupported in [
      stamp,
      point,
      FieldValue.serverTimestamp(),
      double.nan,
      double.infinity,
      {'nested': stamp},
      [point],
      {1: 'non-string key'},
    ]) {
      final issue = PeopleSnapshot.fromContacts(_Snapshot({
        'contact': {..._profile(), 'birth': unsupported},
      })).issues.single;
      expect(issue.canRepair, isFalse);
      expect(issue.canDelete, isFalse);
    }
    final raw = {
      ..._profile(),
      'birth': '2001-02-29',
      'createdAt': stamp,
      'unknownNative': point,
      'backup': {
        'history': ['original'],
      },
    };
    final issue =
        PeopleSnapshot.fromContacts(_Snapshot({'contact': raw})).issues.single;
    expect(issue.canRepair, isTrue);
    expect(identical(issue.raw['createdAt'], stamp), isTrue);
    expect(identical(issue.raw['unknownNative'], point), isTrue);
    expect(issue.createdAt, stamp);
    (raw['backup'] as Map)['history'] = ['later'];
    expect((issue.raw['backup'] as Map)['history'], ['original']);
    expect(() => (issue.raw['backup'] as Map).clear(), throwsUnsupportedError);
    expect(() => ((issue.raw['backup'] as Map)['history'] as List).clear(),
        throwsUnsupportedError);
  });

  test('safe names use only trimmed strings and at most 12 Unicode characters',
      () {
    final cases = <Object?, String>{
      null: '이름 확인 필요',
      123: '이름 확인 필요',
      <String>[]: '이름 확인 필요',
      '  ': '이름 확인 필요',
      '  Person  ': 'Person',
      'abcdefghijklmnop': 'abcdefghijkl',
      '가나다라마바사아자차카타파하': '가나다라마바사아자차카타',
      String.fromCharCodes(List.filled(13, 0x1f600)):
          String.fromCharCodes(List.filled(12, 0x1f600)),
    };
    for (final entry in cases.entries) {
      final raw = {'name': entry.key, 'birth': 'private-date'};
      for (final report in [
        PeopleSnapshot.fromContacts(_Snapshot({'private-id': raw})),
        PeopleSnapshot.fromLinks(_Snapshot({'private-id': raw})),
      ]) {
        final issue = report.issues.single;
        expect(issue.safeName, entry.value);
        expect(issue.label, isNot(contains('private-date')));
        expect(issue.label, isNot(contains('private-id')));
      }
    }
  });

  test('links accept missing legacy timestamp and empty matched names', () {
    final raw = _link();
    final report = PeopleSnapshot.fromLinks(_Snapshot({
      'legacy': raw,
      'current': {..._link(), 'createdAt': Timestamp(123, 456)},
      'unnamed': {
        'name': '',
        'card': {...raw['card'] as Map, 'name': ''},
      },
    }));
    expect(report.issues, isEmpty);
    expect(
        report.items.map((item) => item.uid), ['legacy', 'current', 'unnamed']);
    expect(report.items.first.createdAt, isNull);
    expect(report.items[1].createdAt, Timestamp(123, 456));
    expect(report.items.last.displayName, '이름 미설정');
    (raw['card'] as Map)['elements'][0] = 8;
    expect(report.items.first.card.elementCounts, [2, 1, 1, 1, 1]);
    expect(() => report.items.first.card.elementCounts.clear(),
        throwsUnsupportedError);
  });

  final invalidLinks = <String, Map<String, dynamic>>{
    'no name': _link()..remove('name'),
    'null name': {..._link(), 'name': null},
    'typed name': {..._link(), 'name': 12},
    'long name': {..._link(), 'name': 'a' * 13},
    'mismatch': {..._link(), 'name': 'Different'},
    'no card': _link()..remove('card'),
    'null card': {..._link(), 'card': null},
    'typed card': {..._link(), 'card': []},
    'null timestamp': {..._link(), 'createdAt': null},
    'typed timestamp': {..._link(), 'createdAt': 123},
    for (final entry in <String, Object?>{
      'name': 'a' * 13,
      'gan': 10,
      'yearZhi': -1,
      'elements': [1, 2, 3],
    }.entries)
      'card ${entry.key}': {
        ..._link(),
        'card': {..._link()['card'] as Map, entry.key: entry.value},
      },
    'fractional gan': {
      ..._link(),
      'card': {..._link()['card'] as Map, 'gan': 0.0},
    },
    'bad count sum': {
      ..._link(),
      'card': {
        ..._link()['card'] as Map,
        'elements': [1, 1, 1, 1, 1]
      },
    },
    'bad count types': {
      ..._link(),
      'card': {
        ..._link()['card'] as Map,
        'elements': [2.0, 1, 1, 1, 1]
      },
    },
  };
  for (final entry in invalidLinks.entries) {
    test('invalid link ${entry.key} remains an unrepairable issue', () {
      final raw = {...entry.value, 'unexpectedPrivate': 'do-not-render'};
      expect(LinkPerson.fromDoc(_Doc('peer', raw)), isNull);
      final report = PeopleSnapshot.fromLinks(_Snapshot({'peer': raw}));
      expect(report.items, isEmpty);
      final issue = report.issues.single;
      expect(issue.id, 'peer');
      expect(issue.kind, PersonReadKind.link);
      expect(issue.raw, raw);
      expect(issue.version, isNull);
      expect(issue.draft, isNull);
      expect(issue.canRepair, isFalse);
      expect(issue.canDelete, isFalse);
      expect(issue.label, isNot(contains('do-not-render')));
    });
  }

  test('link issues expose only correctly typed generation timestamps', () {
    final stamp = Timestamp(123, 456);
    final report = PeopleSnapshot.fromLinks(_Snapshot({
      'stamped': {'createdAt': stamp},
      'wrong': {'createdAt': 'private-timestamp'},
    }));
    expect(report.issues.first.createdAt, stamp);
    expect(report.issues.last.createdAt, isNull);
  });

  for (final cache in [false, true]) {
    for (final pending in [false, true]) {
      test('empty snapshots preserve cache=$cache pending=$pending', () {
        final snapshot = _Snapshot({}, cache: cache, pending: pending);
        for (final report in [
          PeopleSnapshot.fromContacts(snapshot),
          PeopleSnapshot.fromLinks(snapshot),
        ]) {
          expect(report.fromCache, cache);
          expect(report.hasPendingWrites, pending);
          expect(report.items, isEmpty);
          expect(report.issues, isEmpty);
          expect(() => report.items.clear(), throwsUnsupportedError);
          expect(() => report.issues.clear(), throwsUnsupportedError);
        }
      });
    }
  }

  test('snapshot constructor defensively copies caller-owned lists', () {
    final items = [1];
    final issues = <PersonReadIssue>[];
    final report = PeopleSnapshot(
        items: items,
        issues: issues,
        fromCache: false,
        hasPendingWrites: false);
    items.clear();
    issues.add(PersonReadIssue(
        id: 'link',
        safeName: 'Person',
        label: 'Issue',
        kind: PersonReadKind.link,
        raw: {},
        canRepair: true,
        canDelete: true));
    expect(report.items, [1]);
    expect(report.issues, isEmpty);
    expect(issues.single.canRepair, isFalse);
    expect(issues.single.canDelete, isFalse);
  });
}
