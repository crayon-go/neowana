// Run offline, without dependency resolution:
// flutter test --no-pub test/invite_repo_test.dart test/connection_repo_test.dart --reporter expanded
// flutter analyze --no-pub test/invite_repo_test.dart test/connection_repo_test.dart test/invite_connection_test_support.dart
// Isolation check: append test/auth_deletion_test.dart and
// --test-randomize-ordering-seed=26719 to the test command above.
// Uses installed cloud_firestore_platform_interface 8.0.7 Pigeon messages and
// method_channel_firestore.dart's transaction event protocol. This scripts
// snapshots and optional optimistic read conflicts, NOT production rules.
// Lifecycle rules/emulator integration must run separately after parent changes.
// Account changes during both root and invite transaction reads are covered by
// regression tests. Server rules remain authoritative at native commit time.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_deletion_test_support.dart';

export 'package:cloud_firestore_platform_interface/src/pigeon/messages.pigeon.dart'
    show InternalTransactionType, InternalTransactionResult;

// FirestoreMessageCodec only decodes native-to-Dart values. Add the exact
// outbound tags from the installed SDK for this mock native endpoint.
class _HostCodec extends PigeonCodec {
  const _HostCodec();

  @override
  Object? readValueOfType(int type, ReadBuffer buffer) {
    switch (type) {
      case 187: // serverTimestamp; resolve to a fixed mock commit timestamp.
        return Timestamp(123, 0);
      case 192: // FieldPath used by update maps and queries.
        return FieldPath(List.generate(
            readSize(buffer), (_) => readValue(buffer)! as String));
      case 196: // Firestore instance in transaction listen arguments.
        return [readValue(buffer), readValue(buffer), readValue(buffer)];
      case 198: // Firestore settings.
        return readValue(buffer);
      default:
        return super.readValueOfType(type, buffer);
    }
  }
}

class RepoFirestoreMocks {
  RepoFirestoreMocks(this.identity);
  final DeletionMocks identity;
  final docs = <String, Map<String, dynamic>>{};
  final reads = <String>[];
  final transactions = <List<InternalTransactionCommand>>[];
  final results = <InternalTransactionResult>[];
  final batches = <List<InternalTransactionCommand>>[];
  final updates = <InternalTransactionCommand>[];
  final unexpectedErrors = <Object>[];
  int transactionCount = 0;
  int queryCount = 0;
  final transactionTimeouts = <int>[];
  bool retryReadConflicts = false;
  final _transactionReads = <String, Map<String, String>>{};
  FutureOr<void> Function(List<InternalTransactionCommand> writes)?
      beforeTransactionCommit;
  FutureOr<void> Function(List<InternalTransactionCommand> writes)?
      afterTransactionCommit;
  FutureOr<void> Function(String path, bool transaction)? beforeRead;
  FutureOr<void> Function()? beforeQuery;
  void Function()? beforeBatch;
  FutureOr<void> Function(String path)? beforeUpdate;
  final _channels = <String>{};
  static const _prefix =
      'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.';
  static const _codec = _HostCodec();
  static const _eventCodec = StandardMethodCodec(_codec);
  final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  InternalSnapshotMetadata get _metadata =>
      InternalSnapshotMetadata(hasPendingWrites: false, isFromCache: false);

  InternalDocumentSnapshot _snapshot(String path) => InternalDocumentSnapshot(
      path: path, data: docs[path], metadata: _metadata);

  void install() {
    identity.reset();
    identity.blockNetwork();
    final guard = _messenger.allMessagesHandler!;
    _messenger.allMessagesHandler = (channel, handler, message) {
      if (_channels.contains(channel) && handler != null) {
        return handler(message);
      }
      return guard(channel, handler, message);
    };
    addTearDown(() {
      for (final channel in _channels) {
        _messenger.setMockMessageHandler(channel, null);
      }
      _messenger.allMessagesHandler = guard;
      expect(unexpectedErrors, isEmpty, reason: 'Mock protocol must be exact');
    });

    _handle('documentReferenceGet', (args) async {
      final request = args[1]! as DocumentReferenceRequest;
      expectSync(request.source, Source.server);
      reads.add('get:${request.path}');
      await beforeRead?.call(request.path, false);
      return _snapshot(request.path);
    });
    _handle('transactionCreate', (args) {
      transactionTimeouts.add(args[1]! as int);
      final id = 'tx${++transactionCount}';
      _transactionReads[id] = {};
      final channel = _eventChannel(id);
      _channels.add(channel);
      _messenger.setMockMethodCallHandler(MethodChannel(channel, _eventCodec),
          (call) async {
        if (call.method == 'listen') {
          _emit(id, {'appName': '[DEFAULT]'});
        } else {
          expectSync(call.method, 'cancel');
        }
        return null;
      });
      return id;
    });
    _handle('transactionGet', (args) async {
      final path = args[2]! as String;
      reads.add('${args[1]}:$path');
      await beforeRead?.call(path, true);
      _transactionReads[args[1]]![path] = docs[path].toString();
      return _snapshot(path);
    });
    _handle('transactionStoreResult', (args) async {
      final result = args[1]! as InternalTransactionResult;
      results.add(result);
      final writes =
          (args[2] as List?)?.cast<InternalTransactionCommand>() ?? [];
      transactions.add(writes);
      if (result == InternalTransactionResult.success) {
        final id = args[0]! as String;
        try {
          await beforeTransactionCommit?.call(writes);
        } on PlatformException catch (error) {
          _emit(id, {
            'error': {'code': error.code, 'message': error.message}
          });
          return null;
        }
        if (retryReadConflicts &&
            _transactionReads[id]!
                .entries
                .any((entry) => docs[entry.key].toString() != entry.value)) {
          _transactionReads[id]!.clear();
          _emit(id, {'appName': '[DEFAULT]'});
          return null;
        }
        _apply(writes);
        await afterTransactionCommit?.call(writes);
        _emit(id, {'complete': true});
      }
      return null;
    });
    _handle('queryGet', (args) async {
      queryCount++;
      final collection = args[1]! as String;
      expectSync(collection, isIn(['connections', 'users/actor/links']));
      expectSync(args[2], false);
      expectSync((args[4]! as InternalGetOptions).source, Source.server);
      final filters = (args[3]! as InternalQueryParameters).where!;
      if (collection == 'connections') {
        expectSync(filters, hasLength(1));
        final filter = filters.single! as List;
        expectSync((filter[0] as FieldPath).components, ['uids']);
        expectSync(filter[1], 'array-contains');
        expectSync(filter[2], 'actor');
      } else {
        expectSync(filters, isEmpty);
      }
      await beforeQuery?.call();
      return InternalQuerySnapshot(
        documents: [
          for (final path in docs.keys)
            if (path.startsWith('$collection/') &&
                path.split('/').length == collection.split('/').length + 1 &&
                (collection != 'connections' ||
                    (docs[path]!['uids'] as List).contains('actor')))
              _snapshot(path),
        ],
        documentChanges: [],
        metadata: _metadata,
      );
    });
    _handle('documentReferenceUpdate', (args) async {
      final request = args[1]! as DocumentReferenceRequest;
      final write = InternalTransactionCommand(
          type: InternalTransactionType.update,
          path: request.path,
          data: request.data);
      updates.add(write);
      await beforeUpdate?.call(request.path);
      if (!docs.containsKey(request.path)) {
        throw PlatformException(code: 'not-found');
      }
      _apply([write]);
      return null;
    });
    _handle('writeBatchCommit', (args) {
      final writes = (args[1]! as List).cast<InternalTransactionCommand>();
      batches.add(writes);
      beforeBatch?.call();
      _apply(writes);
      return null;
    });
  }

  void _handle(
      String method, FutureOr<Object?> Function(List<Object?>) callback) {
    final channel = BasicMessageChannel<Object?>('$_prefix$method', _codec);
    _channels.add(channel.name);
    _messenger.setMockDecodedMessageHandler(channel, (message) async {
      try {
        return [await callback((message! as List).cast<Object?>())];
      } on PlatformException catch (error) {
        return [error.code, error.message, error.details];
      } catch (error) {
        unexpectedErrors.add(error);
        rethrow;
      }
    });
  }

  String _eventChannel(String id) =>
      'plugins.flutter.io/firebase_firestore/transaction/$id';

  void _emit(String id, Map<String, Object?> event) {
    scheduleMicrotask(() {
      _messenger.handlePlatformMessage(
          _eventChannel(id), _eventCodec.encodeSuccessEnvelope(event), (_) {});
    });
  }

  static Map<String, dynamic> data(InternalTransactionCommand command) => {
        for (final entry in command.data!.entries)
          (entry.key is FieldPath
              ? (entry.key as FieldPath).components.single
              : entry.key! as String): entry.value,
      };

  void _apply(List<InternalTransactionCommand> writes) {
    for (final write in writes) {
      switch (write.type) {
        case InternalTransactionType.set:
          docs[write.path] = data(write);
        case InternalTransactionType.update:
          expectSync(docs.containsKey(write.path), isTrue);
          docs[write.path]!.addAll(data(write));
        case InternalTransactionType.deleteType:
          docs.remove(write.path);
        case InternalTransactionType.get:
          fail('Unexpected get command');
      }
    }
  }
}
