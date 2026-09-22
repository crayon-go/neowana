import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/contact_outbox.dart';
import 'package:neowana/data/profile.dart';

import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final profile = Profile(
      name: 'Local', birth: DateTime(1990, 1, 1), gender: Gender.unspecified);
  ContactOp op(String id, {String uid = 'A', String? target, Profile? p}) =>
      ContactOp(
          uid: uid,
          id: id,
          contactId: target ?? id,
          kind: ContactOpKind.create,
          profile: (p ?? profile).toJson());
  late RecordPreferencesFake disk;
  setUp(() {
    disk = RecordPreferencesFake({})..install();
  });

  test('restart loads the exact ID and immutable payload; open does not write',
      () async {
    final box = await ContactOutbox.open('A');
    await box.put(op('stable'));
    final raw = await disk.persisted(ContactOutbox.storageKey('A'));
    disk.install();
    final reopened = await ContactOutbox.open('A');
    expect(identical(reopened, box), isFalse);
    expect(reopened.pending.single.toJson(), box.pending.single.toJson());
    expect(await disk.persisted(ContactOutbox.storageKey('A')), raw);
    expect(disk.writes, hasLength(1));
    expect(() => reopened.pending.clear(), throwsUnsupportedError);
    expect(() => reopened.pending.single.profile!['name'] = 'Changed',
        throwsUnsupportedError);
  });

  for (final throws in [false, true]) {
    test('failed ${throws ? 'throw' : 'false'} is not adopted on A B A reopen',
        () async {
      final a = await ContactOutbox.open('A');
      await a.put(op('committed'));
      disk.cacheBeforeCommit = true;
      disk.beforeWrite = (_, __) {
        if (throws) throw StateError('disk');
        return false;
      };
      await expectLater(
          a.put(op('uncommitted')), throwsA(isA<ContactLocalException>()));
      final b = await ContactOutbox.open('B');
      expect(b.pending, isEmpty);
      final again = await ContactOutbox.open('A');
      expect(identical(a, again), isTrue);
      expect(again.pending.map((e) => e.id), ['committed']);
      disk.beforeWrite = null;
      await again.put(op('next'));
      expect(
          jsonDecode(
              (await disk.persisted(ContactOutbox.storageKey('A'))) as String),
          hasLength(2));
      disk.install();
      expect((await ContactOutbox.open('A')).pending.map((e) => e.id),
          ['committed', 'next']);
    });
  }

  test(
      'A B A shares the in-progress write queue and separate UID notifications',
      () async {
    final a = await ContactOutbox.open('A');
    final gate = Completer<bool>();
    disk.beforeWrite =
        (key, _) => key == ContactOutbox.storageKey('A') ? gate.future : true;
    final first = a.put(op('one'));
    await Future<void>.delayed(Duration.zero);
    final b = await ContactOutbox.open('B');
    var bChanges = 0;
    b.changes.addListener(() {
      bChanges++;
    });
    await b.put(op('b', uid: 'B'));
    final a2 = await ContactOutbox.open('A');
    final second = a2.put(op('two'));
    expect(a.pending, isEmpty);
    gate.complete(true);
    await Future.wait([first, second]);
    expect(a2.pending.map((e) => e.id), ['one', 'two']);
    expect(bChanges, 1);
    expect(b.pending.single.id, 'b');
  });

  test(
      'same target same input reuses ID; changed text/kind/base cannot replace job',
      () async {
    final box = await ContactOutbox.open('A');
    final original = await box.put(op('first', target: 'target'));
    expect(await box.put(op('new-id', target: 'target')), same(original));
    final changed = Profile(
        name: 'Changed',
        birth: DateTime(1990, 1, 1),
        gender: Gender.unspecified);
    await expectLater(box.put(op('other', target: 'target', p: changed)),
        throwsA(isA<ContactPendingException>()));
    await expectLater(
        box.put(ContactOp(
            uid: 'A',
            id: 'delete',
            contactId: 'target',
            kind: ContactOpKind.delete,
            expectedVersion: 0,
            expectedRaw: profile.toJson())),
        throwsA(isA<ContactPendingException>()));
    expect(box.pending.single, same(original));
    expect(disk.writes, hasLength(1));
  });

  for (final raw in [
    '{broken',
    12,
    '{}',
    jsonEncode([
      {
        ...op('malformed').toJson(),
        'profile': {...profile.toJson(), 'lunar': 'false'}
      }
    ]),
    jsonEncode([
      op('good').toJson(),
      {
        ...op('bad').toJson(),
        'profile': {'name': 'broken'}
      }
    ]),
    jsonEncode([op('wrong', uid: 'B').toJson()]),
    jsonEncode([
      op('one', target: 'same').toJson(),
      op('two', target: 'same').toJson()
    ]),
  ]) {
    test('corrupt journal preserved without pruning or writes: ${raw.hashCode}',
        () async {
      disk = RecordPreferencesFake({ContactOutbox.storageKey('A'): raw})
        ..install();
      final box = await ContactOutbox.open('A');
      expect(box.corruption, isNotNull);
      expect(box.preservedRaw, raw);
      await expectLater(
          box.put(op('new')), throwsA(isA<ContactLocalException>()));
      expect(await disk.persisted(ContactOutbox.storageKey('A')), raw);
      expect(disk.writes, isEmpty);
    });
  }

  test('50 entry cap rejects before disk write; UID keys are escaped',
      () async {
    final box = await ContactOutbox.open('A');
    for (var i = 0; i < 50; i++) {
      await box.put(op('$i'));
    }
    await expectLater(
        box.put(op('overflow')), throwsA(isA<ContactLocalException>()));
    expect(disk.writes, hasLength(50));
    expect(
        ContactOutbox.storageKey('A/B::C'), 'contact_outbox_v1::A%2FB%3A%3AC');
  });
}
