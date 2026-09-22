// Native endpoint fixtures exercise actual FlutterFire QuerySnapshot decoding.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart'
    show
        FirestorePigeonFirebaseApp,
        InternalDocumentSnapshot,
        InternalGetOptions,
        InternalQueryParameters,
        InternalQuerySnapshot,
        InternalSnapshotMetadata,
        PigeonCodec;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/data/remote/connection_repo.dart';
import 'package:neowana/data/remote/contact_repo.dart';
import 'package:neowana/data/remote/people_snapshot.dart';

import 'auth_deletion_test_support.dart';

class _NativeSnapshots {
  static const _host =
      'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.';
  static const _codec = StandardMethodCodec(PigeonCodec());
  static const contacts = 'users/actor/contacts';
  static const links = 'users/actor/links';
  static const friendLinks = 'users/friend/links';
  final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final requests = <String>[];
  final _channels = <String>{};
  final _active = <String, String>{};
  final _ready = <String, Completer<void>>{};
  Map<String, Map<String, dynamic>> documents = {};

  void install() {
    final guard = _messenger.allMessagesHandler!;
    _messenger.allMessagesHandler = (channel, handler, message) {
      if (_channels.contains(channel) && handler != null) {
        return handler(message);
      }
      return guard(channel, handler, message);
    };
    for (final method in ['querySnapshot', 'queryGet']) {
      final channel =
          BasicMessageChannel<Object?>('$_host$method', const PigeonCodec());
      _channels.add(channel.name);
      _messenger.setMockDecodedMessageHandler(channel, (message) async {
        final args = message! as List;
        expect((args[0] as FirestorePigeonFirebaseApp).appName, '[DEFAULT]');
        final path = args[1] as String;
        expect(path, isIn([contacts, links, friendLinks]));
        expect(args[2], false);
        final query = args[3] as InternalQueryParameters;
        expect(query.where, isEmpty);
        expect(query.limit, isNull);
        expect(query.orderBy, isEmpty);
        expect((args[4] as InternalGetOptions).source, Source.serverAndCache);
        requests.add(path);
        if (method == 'queryGet') {
          return [snapshot(path, cache: true, pending: false)];
        }
        expect(args[5], true, reason: 'Metadata-only updates must be reported');
        expect(args[6], ListenSource.defaultSource);
        final id = 'people-parser-${requests.length}';
        final event = 'plugins.flutter.io/firebase_firestore/query/$id';
        _channels.add(event);
        _messenger.setMockMethodCallHandler(MethodChannel(event, _codec),
            (call) async {
          if (call.method == 'listen') {
            _active[path] = event;
            _ready.putIfAbsent(path, Completer<void>.new).complete();
          } else {
            expect(call.method, 'cancel');
            _active.remove(path);
          }
          return null;
        });
        return [id];
      });
    }
    addTearDown(() {
      _messenger.allMessagesHandler = guard;
      for (final channel in _channels) {
        _messenger.setMockMessageHandler(channel, null);
      }
      expect(_active, isEmpty);
    });
  }

  Future<void> ready(String path) =>
      _ready.putIfAbsent(path, Completer<void>.new).future;

  InternalQuerySnapshot snapshot(String path,
      {required bool cache, required bool pending}) {
    final metadata =
        InternalSnapshotMetadata(hasPendingWrites: pending, isFromCache: cache);
    return InternalQuerySnapshot(
      documents: [
        for (final entry in documents.entries)
          InternalDocumentSnapshot(
              path: '$path/${entry.key}',
              data: entry.value,
              metadata: metadata),
      ],
      documentChanges: [],
      metadata: metadata,
    );
  }

  void emit(String path, {required bool cache, required bool pending}) {
    _messenger.handlePlatformMessage(
        _active[path]!,
        _codec.encodeSuccessEnvelope(
            snapshot(path, cache: cache, pending: pending)),
        (_) {});
  }

  void error(String path) {
    _messenger.handlePlatformMessage(
        _active[path]!,
        _codec.encodeErrorEnvelope(
            code: 'unavailable', message: 'Offline fixture'),
        (_) {});
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final identity = DeletionMocks();
  late _NativeSnapshots native;
  setUpAll(identity.install);
  setUp(() {
    identity.reset();
    identity.blockNetwork();
    native = _NativeSnapshots()..install();
  });

  test(
      'watch streams decode native metadata without querying other collections',
      () async {
    native.documents = {
      'damaged': {
        'name': 'Person',
        'birth': '2001-02-29',
        'gender': 'unspecified',
        'createdAt': Timestamp(123, 456),
      },
    };
    final streams = <String, Stream<PeopleSnapshot<Object>>>{
      _NativeSnapshots.contacts: ContactRepo.instance.watch(),
      _NativeSnapshots.links: ConnectionRepo.instance.watchLinks('actor'),
      _NativeSnapshots.friendLinks:
          ConnectionRepo.instance.watchLinks('friend'),
    };
    for (final entry in streams.entries) {
      final iterator = StreamIterator(entry.value);
      var next = iterator.moveNext();
      await native.ready(entry.key);
      for (final (cache, pending) in [
        (true, true),
        (false, true),
        (true, false),
        (false, false),
      ]) {
        native.emit(entry.key, cache: cache, pending: pending);
        expect(await next, isTrue);
        final report = iterator.current;
        expect(report.fromCache, cache);
        expect(report.hasPendingWrites, pending);
        expect(report.items, isEmpty);
        final issue = report.issues.single;
        expect(issue.safeName, 'Person');
        expect(issue.createdAt, Timestamp(123, 456));
        expect(issue.raw['createdAt'], isA<Timestamp>());
        expect(issue.canRepair, entry.key == _NativeSnapshots.contacts);
        next = iterator.moveNext();
      }
      await iterator.cancel();
      expect(await next, isFalse);
    }
    expect(native.requests, streams.keys.toList());
    expect(identity.events, isEmpty);
  });

  test('fetchLinks returns a report rather than silently discarding bad cards',
      () async {
    native.documents = {
      'good': {
        'name': 'Person',
        'card': {
          'name': 'Person',
          'gan': 0,
          'yearZhi': 0,
          'elements': [2, 1, 1, 1, 1],
        },
      },
      'bad': {'name': 'Damaged', 'card': <String, dynamic>{}},
    };
    final report = await ConnectionRepo.instance.fetchLinks('actor');
    expect(report.items.single.uid, 'good');
    expect(report.issues.single.id, 'bad');
    expect(report.issues.single.safeName, 'Damaged');
    expect(report.fromCache, isTrue);
    expect(report.hasPendingWrites, isFalse);
    expect(native.requests, [_NativeSnapshots.links]);
  });

  test('query errors remain errors, never a misleading empty people report',
      () async {
    final iterator = StreamIterator(ContactRepo.instance.watch());
    final next = iterator.moveNext();
    await native.ready(_NativeSnapshots.contacts);
    final failure = expectLater(
        next,
        throwsA(isA<FirebaseException>()
            .having((e) => e.code, 'code', 'unavailable')));
    native.error(_NativeSnapshots.contacts);
    await failure;
    await iterator.cancel();
    expect(native.requests, [_NativeSnapshots.contacts]);
  });
}
