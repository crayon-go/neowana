// Offline Pigeon transaction driver; no native locking, retries, or rules.
// Only import transaction channels are allowed by the shared network guard.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:cloud_firestore_platform_interface/src/pigeon/messages.pigeon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_deletion_test_support.dart';

class _ImportHostCodec extends PigeonCodec {
  const _ImportHostCodec();

  @override
  Object? readValueOfType(int type, ReadBuffer buffer) {
    switch (type) {
      case 196: // Firestore instance in transaction listen arguments.
        return [readValue(buffer), readValue(buffer), readValue(buffer)];
      case 198: // Firestore settings.
        return readValue(buffer);
      default:
        return super.readValueOfType(type, buffer);
    }
  }
}

class ContactImportMocks {
  ContactImportMocks(this.identity);
  final DeletionMocks identity;
  final docs = <String, Map<String, dynamic>>{};
  final reads = <String>[];
  final commits = <String>[];
  final unexpectedErrors = <Object>[];
  final _snapshots = <String, Map<String, bool>>{};
  final _channels = <String>{};
  int transactionCount = 0;
  int? failCommitNumber;
  void Function()? beforeAttempt;
  FutureOr<void> Function(String path)? beforeRead;
  void Function()? afterCommit;
  static const _prefix =
      'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.';
  static const _codec = _ImportHostCodec();
  static const _eventCodec = StandardMethodCodec(_codec);
  final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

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
      expect(unexpectedErrors, isEmpty, reason: 'Exact import Pigeon protocol');
    });

    _handle('transactionCreate', (args) {
      final app = args[0]! as FirestorePigeonFirebaseApp;
      expectSync(app.appName, '[DEFAULT]');
      expectSync(args[1], 20000);
      expectSync(args[2], 5);
      final id = 'contact-import-${++transactionCount}';
      _snapshots[id] = {};
      final channel = _eventChannel(id);
      _channels.add(channel);
      _messenger.setMockMethodCallHandler(MethodChannel(channel, _eventCodec),
          (call) async {
        if (call.method == 'listen') {
          beforeAttempt?.call();
          _emit(id, {'appName': '[DEFAULT]'});
        } else {
          expectSync(call.method, 'cancel');
        }
        return null;
      });
      return id;
    });
    _handle('transactionGet', (args) async {
      final id = args[1]! as String;
      final path = args[2]! as String;
      expectSync(_snapshots.containsKey(id), isTrue);
      expectSync(path, matches(r'^users/actor/contacts/import_[0-9a-f]{64}$'));
      reads.add(path);
      await beforeRead?.call(path);
      _snapshots[id]![path] = docs.containsKey(path);
      return InternalDocumentSnapshot(
        path: path,
        data: docs[path],
        metadata: InternalSnapshotMetadata(
            hasPendingWrites: false, isFromCache: false),
      );
    });
    _handle('transactionStoreResult', (args) {
      final id = args[0]! as String;
      expectSync(_snapshots.containsKey(id), isTrue);
      final result = args[1]! as InternalTransactionResult;
      final writes =
          (args[2] as List?)?.cast<InternalTransactionCommand>() ?? [];
      if (result == InternalTransactionResult.failure) {
        expectSync(writes, isEmpty);
        return null;
      }
      expectSync(writes.length, lessThanOrEqualTo(1));
      for (final write in writes) {
        expectSync(write.type, InternalTransactionType.set);
        expectSync(_snapshots[id]![write.path], false,
            reason: 'Must read a missing document before set');
      }
      if (id == 'contact-import-$failCommitNumber') {
        _emit(id, {
          'error': {
            'code': 'unavailable',
            'message': 'Offline scripted failure'
          }
        });
        return null;
      }
      for (final write in writes) {
        docs[write.path] = Map<String, dynamic>.from(write.data!);
        commits.add(write.path);
      }
      afterCommit?.call();
      _emit(id, {'complete': true});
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
}
