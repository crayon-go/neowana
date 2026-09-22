// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/firebase_boot.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/record_store.dart';
import 'package:neowana/data/day_record.dart';
import 'package:neowana/widgets/record_export.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_deletion_test_support.dart';
import 'record_test_support.dart';

class _ExportIdentity extends DeletionMocks {
  late final _exportAuth = _ExportAuth(this);
  @override
  _ExportAuth get auth => _exportAuth;
}

class _ExportAuth extends MockDeletionAuth {
  _ExportAuth(super.mocks);
  final changes = StreamController<UserPlatform?>.broadcast(sync: true);
  @override
  Stream<UserPlatform?> authStateChanges() => changes.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const day = '20260101';
  const accountA = 'private-uid/A';
  const accountB = 'private-uid/B';
  final identity = _ExportIdentity()..install();
  late RecordPreferencesFake fake;

  Future<RecordStore> load(Map<String, Object> initial, {String? uid}) async {
    fake = RecordPreferencesFake(initial)..install();
    await Prefs.init();
    await Prefs.instance.activateAccount(uid);
    await RecordStore.init(accountUid: uid);
    return RecordStore.instance;
  }

  Future<void> open(
    WidgetTester tester,
    RecordStore store,
    Future<ShareResult> Function(ShareParams) share,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showRecordExportForTesting(context, store: store, share: share),
            child: const Text('Export'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    identity.reset();
    identity.blockNetwork();
    FirebaseBoot.ready = false;
  });
  tearDown(() => SharedPreferences.setMockInitialValues({}));
  tearDownAll(() => identity.auth.changes.close());

  for (final result in ['success', 'false', 'throw']) {
    test('snapshot waits for pending commit: $result', () async {
      final raw = jsonEncode({
        day: {'d': 'confirmed', 't': 81}
      });
      final store = await load({'records_v1': raw});
      fake.cacheBeforeCommit = true;
      final gate = Completer<bool>();
      final started = Completer<void>();
      fake.beforeWrite = (_, __) {
        started.complete();
        return gate.future;
      };
      var notifications = 0;
      store.changes.addListener(() => notifications++);
      final write = store.setDiary(day, 'pending');
      final checked =
          result == 'success' ? write : expectLater(write, throwsStateError);
      await started.future;
      var exported = false;
      final snapshotFuture = store.exportSnapshot().then((value) {
        exported = true;
        return value;
      });
      await Future<void>.delayed(Duration.zero);
      expect(exported, isFalse);
      expect(store.changes.value, 0);
      expect(notifications, 0);
      if (result == 'throw') {
        gate.completeError(StateError('offline fake failure'));
      } else {
        gate.complete(result == 'success');
      }
      await checked;
      final reads = fake.reads;
      final writes = List.of(fake.writes);
      final snapshot = await snapshotFuture;
      expect(snapshot['records'][day]['d'],
          result == 'success' ? 'pending' : 'confirmed');
      expect(snapshot['records'][day]['t'], 81);
      expect(store.changes.value, result == 'success' ? 1 : 0);
      expect(notifications, result == 'success' ? 1 : 0);
      expect(fake.reads, reads);
      expect(fake.writes, writes);
      await RecordStore.init();
      expect(RecordStore.current, same(store));
      expect((await store.exportSnapshot())['records'], snapshot['records']);
    });
  }

  test('snapshot includes writes enqueued while it waits', () async {
    final store = await load({});
    final gate = Completer<bool>();
    fake.beforeWrite = (_, __) => gate.future;
    final first = store.setDiary(day, 'first');
    final snapshot = store.exportSnapshot();
    final second = store.setHit('20260102', Hit.yes);
    gate.complete(true);
    await Future.wait([first, second]);
    expect((await snapshot)['records'], {
      day: {'d': 'first'},
      '20260102': {'h': 'yes'},
    });
    expect(store.changes.value, 2);
  });

  test('raw unknown fields, invalid entries and recovery are detached JSON',
      () async {
    final entries = {
      day: {
        'd': 'original',
        'extension': {
          'items': [1, null]
        }
      },
      '20260102': {
        'h': 'future-value',
        'payload': [1, 2]
      },
      'invalid-date': ['unparsed'],
      '20260103': null,
    };
    final raw = ' ${jsonEncode(entries)}\n';
    const backup = '{older recovery\n';
    final store = await load({
      'records_v1': raw,
      'records_recovery_v1': backup,
    });
    expect(store.hasExportData, isTrue);
    expect(store.changes.value, 0);
    await store.setDiary(day, 'edited');
    final reads = fake.reads;
    final writes = List.of(fake.writes);
    final snapshot = await store.exportSnapshot();
    expect(snapshot['schemaVersion'], 1);
    expect(DateTime.parse(snapshot['exportedAtUTC'] as String).isUtc, isTrue);
    expect(snapshot['scope'], 'guest');
    expect(snapshot['records']['20260102'], entries['20260102']);
    expect(snapshot['records']['invalid-date'], ['unparsed']);
    expect(snapshot['records'].containsKey('20260103'), isTrue);
    expect(snapshot['validRecords'], {
      day: {'d': 'edited'}
    });
    expect(snapshot['recovery'], {'source': raw, 'recoverySource': backup});
    snapshot['records'][day]['extension']['items'][0] = 'mutated';
    snapshot['validRecords'][day]['d'] = 'mutated';
    final again = await store.exportSnapshot();
    expect(again['records'][day]['extension']['items'], [1, null]);
    expect(store.get(day)!.diary, 'edited');
    expect(fake.reads, reads);
    expect(fake.writes, writes);
  });

  for (final source in <Object>[
    '{broken\n',
    123,
    true,
    <String>['a', 'b']
  ]) {
    test('preserves first stored source type: $source', () async {
      final store = await load({'records_v1': source});
      expect(store.hasExportData, isTrue);
      final snapshot = await store.exportSnapshot();
      expect(snapshot['records'], isEmpty);
      expect(snapshot['recovery']['source'], source);
      if (source is String) {
        await store.setDiary(day, 'new');
        expect((await store.exportSnapshot())['recovery']['source'], source);
      }
    });
  }

  test('recovery-only data is exportable after restart', () async {
    final store = await load({'records_recovery_v1': '{only backup'});
    expect(store.hasExportData, isTrue);
    expect((await store.exportSnapshot())['recovery'],
        {'recoverySource': '{only backup'});
    expect(fake.writes, isEmpty);
  });

  test('failed backup cache is never claimed as confirmed recovery', () async {
    fake = RecordPreferencesFake({'records_v1': '{broken'})
      ..cacheBeforeCommit = true
      ..install();
    fake.beforeWrite = (_, __) => false;
    await RecordStore.init();
    final store = RecordStore.instance;
    final writes = List.of(fake.writes);
    expect((await store.exportSnapshot())['recovery'], {'source': '{broken'});
    expect(store.changes.value, 0);
    expect(fake.writes, writes);
    expect(await fake.persisted('records_recovery_v1'), isNull);
  });

  test('non-JSON source fails closed without coercion or mutation', () async {
    final store = await load({'records_v1': double.infinity});
    expect(store.hasExportData, isTrue);
    await expectLater(
        store.exportSnapshot(), throwsA(isA<JsonUnsupportedObjectError>()));
    expect(fake.writes, isEmpty);
  });

  test('A snapshot has no B, guest, UID or profile/contact metadata', () async {
    final store = await load({
      for (final uid in [accountA, accountB, null])
        Prefs.storageKey('records_v1', uid): jsonEncode({
          day: {'d': uid == accountA ? 'only A' : 'forbidden other diary'},
        }),
      'profile': '{private-profile-birthday}',
      'contacts': 'private-contacts',
    }, uid: accountA);
    expect(store.ownerUid, accountA);
    await RecordStore.init(accountUid: accountB);
    final snapshot = await store.exportSnapshot();
    expect(snapshot['scope'], 'account');
    expect(snapshot['records'], {
      day: {'d': 'only A'}
    });
    final text = jsonEncode(snapshot);
    for (final secret in [
      accountA,
      accountB,
      'forbidden',
      'birthday',
      'contacts'
    ]) {
      expect(text, isNot(contains(secret)));
    }
  });

  test('CSV preserves quotes/newlines/Unicode and missing historical totals',
      () async {
    final store = await load({
      'records_v1': jsonEncode({
        day: {'h': 'so', 'd': '한글, "quotes"\nnext'},
        '20260102': {'h': 'yes', 't': 0},
        '20260103': {'t': 99},
        '20260104': {},
        'broken': {'d': 'not CSV'},
      }),
    });
    final bytes = recordExportCsv(await store.exportSnapshot());
    expect(bytes.take(3), [0xef, 0xbb, 0xbf]);
    expect(
        utf8.decode(bytes),
        '날짜,평가,저장점수,일기\r\n'
        '"2026-01-01","비슷했어요","","한글, ""quotes""\nnext"\r\n'
        '"2026-01-02","맞았어요","0",""\r\n');
  });

  test('CSV neutralizes formula prefixes without modifying stored diaries',
      () async {
    final formulas = [
      '=1+1',
      '+cmd',
      '-1',
      '@SUM(A1)',
      '  =1',
      '\t+1',
      '\r-1',
      '\n@x',
      '\u0000=1',
      '\ufeff=1',
      '＝1',
      '＋1',
      '－1',
      '＠x'
    ];
    for (final formula in formulas) {
      final store = await load({
        'records_v1': jsonEncode({
          day: {'d': formula}
        })
      });
      final snapshot = await store.exportSnapshot();
      expect(utf8.decode(recordExportCsv(snapshot)), contains('"\'$formula"'));
      expect(store.get(day)!.diary, formula);
      expect(snapshot['records'][day]['d'], formula);
    }
  });

  for (final status in ShareResultStatus.values) {
    testWidgets('native result $status never promises saved backup',
        (tester) async {
      final store = await load({
        'records_v1': jsonEncode({
          day: {'d': 'private'}
        })
      });
      ShareParams? received;
      await open(tester, store, (params) async {
        received = params;
        return ShareResult('fake', status);
      });
      expect(find.textContaining('암호화되지 않습니다'), findsOneWidget);
      expect(find.textContaining('JSON 백업을 권장'), findsOneWidget);
      expect(find.textContaining('게스트 기록만'), findsOneWidget);
      await tester.tap(find.text('JSON'));
      await tester.pumpAndSettle();
      expect(received!.fileNameOverrides, ['records.json']);
      expect(received!.files!.single.mimeType, 'application/json');
      final snapshot = jsonDecode(await received!.files!.single.readAsString());
      expect(snapshot['records'][day]['d'], 'private');
      expect(received!.sharePositionOrigin!.isEmpty, isFalse);
      expect(
          find.textContaining(switch (status) {
            ShareResultStatus.success => '파일을 전달했어요.',
            ShareResultStatus.dismissed => '파일 전달을 취소했어요.',
            ShareResultStatus.unavailable => '파일 전달 결과를 확인할 수 없어요.',
          }),
          findsOneWidget);
      expect(find.textContaining('저장 완료'), findsNothing);
    });
  }

  testWidgets('share exception and serialization failure do not claim success',
      (tester) async {
    var calls = 0;
    for (final source in <Object>[
      jsonEncode({
        day: {'d': 'private'}
      }),
      double.infinity
    ]) {
      final store = await load({'records_v1': source});
      await open(tester, store, (_) async {
        calls++;
        throw StateError('fake adapter failure');
      });
      await tester.tap(find.text('JSON'));
      await tester.pumpAndSettle();
      expect(find.textContaining('준비하거나 전달하지 못했어요'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
    expect(calls, 1);
  });

  testWidgets('dialog cancellation and empty store never invoke share',
      (tester) async {
    final store = await load({});
    expect(store.hasExportData, isFalse);
    var calls = 0;
    Future<ShareResult> share(ShareParams _) async {
      calls++;
      return const ShareResult('', ShareResultStatus.success);
    }

    await open(tester, store, share);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    expect(find.text('내보낼 기록이 없어요.'), findsOneWidget);
    expect(calls, 0);
  });

  for (final width in [320.0, 1024.0]) {
    testWidgets('CSV dialog fits width $width and retains closed dialog anchor',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = await load({
        'records_v1': jsonEncode({
          day: {'d': 'old'}
        })
      });
      final gate = Completer<bool>();
      fake.beforeWrite = (_, __) => gate.future;
      final write = store.setDiary(day, 'committed after dialog');
      ShareParams? received;
      await open(tester, store, (params) async {
        received = params;
        return const ShareResult('', ShareResultStatus.dismissed);
      });
      final anchor = tester.getRect(find.widgetWithText(TextButton, 'CSV'));
      await tester.tap(find.text('CSV'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(received, isNull);
      gate.complete(true);
      await tester.pumpAndSettle();
      await write;
      expect(received!.sharePositionOrigin, anchor);
      expect(received!.fileNameOverrides, ['records.csv']);
      expect(received!.files!.single.mimeType, 'text/csv');
      expect(await received!.files!.single.readAsString(),
          contains('committed after dialog'));
      expect(tester.takeException(), isNull);
    });
  }

  for (final stage in [
    'entry',
    'dialog',
    'pending',
    'share-result',
    'return-A'
  ]) {
    testWidgets('scope change at $stage blocks transfer or new-account toast',
        (tester) async {
      final store = await load({
        Prefs.storageKey('records_v1', accountA): jsonEncode({
          day: {'d': 'A only'}
        })
      }, uid: accountA);
      final gate = Completer<bool>();
      final result = Completer<ShareResult>();
      var calls = 0;
      Future<void> switchTo(String? uid) async {
        await Prefs.instance.activateAccount(uid);
        await RecordStore.init(accountUid: uid);
      }

      if (stage == 'entry') await switchTo(accountB);
      Future<void>? write;
      if (stage == 'pending') {
        fake.beforeWrite = (_, __) => gate.future;
        write = store.setDiary(day, 'pending A');
      }
      await open(tester, store, (_) {
        calls++;
        return result.future;
      });
      if (stage == 'entry') {
        expect(find.byType(AlertDialog), findsNothing);
      } else {
        if (stage == 'dialog' || stage == 'return-A') {
          await switchTo(accountB);
          if (stage == 'return-A') await switchTo(accountA);
        }
        await tester.tap(find.text('JSON'));
        await tester.pumpAndSettle();
        if (stage == 'pending' || stage == 'share-result') {
          await switchTo(null);
        }
        if (stage == 'pending') {
          gate.complete(true);
          await tester.pumpAndSettle();
          await write;
        }
      }
      result.complete(const ShareResult('', ShareResultStatus.success));
      await tester.pumpAndSettle();
      expect(calls, stage == 'share-result' ? 1 : 0);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('store identity mismatch blocks export despite matching Prefs',
      (tester) async {
    final store = await load({
      'records_v1': jsonEncode({
        day: {'d': 'guest'}
      })
    });
    await RecordStore.init(accountUid: accountB);
    await open(tester, store, (_) => throw StateError('must not share'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Firebase identity checked at entry and again after dialog',
      (tester) async {
    final store = await load({
      Prefs.storageKey('records_v1', accountA): jsonEncode({
        day: {'d': 'A'}
      })
    }, uid: accountA);
    FirebaseBoot.ready = true;
    identity.auth.currentUser = identity.user(uid: accountB);
    await open(tester, store, (_) => throw StateError('must not share'));
    expect(find.byType(AlertDialog), findsNothing);
    identity.auth.currentUser = identity.user(uid: accountA);
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    identity.auth.currentUser = identity.user(uid: accountB);
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('transient Firebase switch invalidates even after returning to A',
      (tester) async {
    final store = await load({
      Prefs.storageKey('records_v1', accountA): jsonEncode({
        day: {'d': 'A'}
      })
    }, uid: accountA);
    FirebaseBoot.ready = true;
    identity.auth.currentUser = identity.user(uid: accountA);
    var calls = 0;
    await open(tester, store, (_) async {
      calls++;
      return const ShareResult('', ShareResultStatus.success);
    });
    identity.auth.changes.add(identity.user(uid: accountB));
    identity.auth.changes.add(identity.user(uid: accountA));
    await tester.tap(find.text('JSON'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final uid in [accountA, null]) {
    testWidgets('matching Firebase identity allows only its own scope: $uid',
        (tester) async {
      final store = await load({
        Prefs.storageKey('records_v1', uid): jsonEncode({
          day: {'d': 'selected scope'}
        }),
      }, uid: uid);
      FirebaseBoot.ready = true;
      identity.auth.currentUser = uid == null ? null : identity.user(uid: uid);
      var calls = 0;
      await open(tester, store, (params) async {
        calls++;
        final snapshot = jsonDecode(await params.files!.single.readAsString());
        expect(snapshot['scope'], uid == null ? 'guest' : 'account');
        expect(snapshot['records'][day]['d'], 'selected scope');
        return const ShareResult('', ShareResultStatus.success);
      });
      await tester.tap(find.text('JSON'));
      await tester.pumpAndSettle();
      expect(calls, 1);
    });
  }
}
