// Offline driver for installed cloud_firestore_platform_interface 8.0.7.
// Exact Pigeon messages/codecs; does not simulate native locking or rules.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_deletion_test_support.dart';

class _HostCodec extends PigeonCodec {
  const _HostCodec();
  @override
  Object? readValueOfType(int type, ReadBuffer buffer) => switch (type) {
        187 => 'SERVER_TIMESTAMP',
        192 => FieldPath(List.generate(
            readSize(buffer), (_) => readValue(buffer)! as String)),
        196 => [readValue(buffer), readValue(buffer), readValue(buffer)],
        198 => readValue(buffer),
        _ => super.readValueOfType(type, buffer),
      };
}

class ContactMutationMocks {
  ContactMutationMocks(this.identity);
  final DeletionMocks identity;
  final docs = <String, Map<String, dynamic>>{};
  final reads = <String>[];
  final writes = <InternalTransactionCommand>[];
  final errors = <Object>[];
  final _channels = <String>{};
  final _readPaths = <String, Set<String>>{};
  int transactionCount = 0;
  FutureOr<void> Function()? beforeDispatch;
  FutureOr<void> Function(String)? beforeRead;
  FutureOr<void> Function()? beforeCommit;
  FutureOr<void> Function()? afterCommit;
  bool failCommit = false;
  static const _prefix =
      'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.';
  static const _codec = _HostCodec();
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
      expect(errors, isEmpty, reason: 'Exact contact Pigeon protocol');
    });
    _handle('transactionCreate', (args) async {
      expectSync((args[0]! as FirestorePigeonFirebaseApp).appName, '[DEFAULT]');
      expectSync(args[1], 20000);
      expectSync(args[2], 5);
      await beforeDispatch?.call();
      final id = 'contact-mutation-${++transactionCount}';
      _readPaths[id] = {};
      final channel = _eventChannel(id);
      _channels.add(channel);
      _messenger.setMockMethodCallHandler(MethodChannel(channel, _eventCodec),
          (call) async {
        if (call.method == 'listen') {
          expectSync((call.arguments as Map)['timeout'], 20000);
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
      expectSync(path, matches(r'^users/[^/]+/contacts/[^/]+$'));
      reads.add(path);
      await beforeRead?.call(path);
      _readPaths[id]!.add(path);
      return InternalDocumentSnapshot(
          path: path,
          data: docs[path],
          metadata: InternalSnapshotMetadata(
              hasPendingWrites: false, isFromCache: false));
    });
    _handle('transactionStoreResult', (args) async {
      final id = args[0]! as String;
      final result = args[1]! as InternalTransactionResult;
      final commands =
          (args[2] as List?)?.cast<InternalTransactionCommand>() ?? [];
      if (result == InternalTransactionResult.failure) {
        expectSync(commands, isEmpty);
        return null;
      }
      expectSync(commands.length, lessThanOrEqualTo(1));
      await beforeCommit?.call();
      if (failCommit) {
        _emit(id, {
          'error': {
            'code': 'unavailable',
            'message': 'scripted offline failure'
          }
        });
        return null;
      }
      for (final command in commands) {
        expectSync(_readPaths[id], contains(command.path));
        expectSync(command.type, isNot(InternalTransactionType.deleteType));
        if (command.type == InternalTransactionType.update) {
          expectSync(docs.containsKey(command.path), isTrue);
          // Firestore update uses FieldPath map keys on this installed SDK.
          final values = <String, dynamic>{};
          command.data!.forEach((key, value) {
            values[key is FieldPath
                ? key.components.join('.')
                : key as String] = value;
          });
          docs[command.path] = {...docs[command.path]!, ...values};
        } else {
          expectSync(command.type, InternalTransactionType.set);
          docs[command.path] = Map<String, dynamic>.from(command.data!);
        }
        writes.add(command);
      }
      await afterCommit?.call();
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
      } catch (error) {
        errors.add(error);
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
