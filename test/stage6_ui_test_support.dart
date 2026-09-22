// Offline UI driver. Unexpected native calls and HTTP are rejected by identity.
// ignore_for_file: depend_on_referenced_packages
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/screens/profile_gate.dart';

import 'inyeon_directory_test_support.dart';

class Stage6Session extends ProfileSession {
  bool enabled = true;
  String member = 'actor';
  @override
  String get uid => member;
  @override
  bool get initialized => true;
  @override
  bool get canUseSocial => enabled;
  @override
  Profile get profile => directoryMe;
  void changed() => notifyListeners();
}

Future<void> mountStage6(
    WidgetTester tester, Stage6Session session, Widget child,
    {double width = 390}) async {
  tester.view
    ..physicalSize = Size(width, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
  await tester.pumpWidget(ProfileSessionScope(
      session: session,
      child: MaterialApp(
        theme: InyeonTheme.build(),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: child),
      )));
  await tester.pump();
}

/// New metadata-aware driver; the stage5 shared helper belongs to the parent.
class Stage6Snapshots {
  static const _host =
      'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.querySnapshot';
  static const _codec = StandardMethodCodec(PigeonCodec());
  final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final _channels = <String>{};
  final _active = <String, String>{};
  final requests = <String>[];

  void install() {
    final guard = _messenger.allMessagesHandler!;
    _messenger.allMessagesHandler = (channel, handler, message) =>
        channel == _host || _channels.contains(channel)
            ? handler!(message)
            : guard(channel, handler, message);
    const host = BasicMessageChannel<Object?>(_host, PigeonCodec());
    _messenger.setMockDecodedMessageHandler(host, (message) async {
      final args = message! as List;
      expect((args[0] as FirestorePigeonFirebaseApp).appName, '[DEFAULT]');
      final path = args[1] as String;
      expect(
          path,
          isIn([
            'users/actor/links',
            'users/actor/contacts',
            'users/peer/links'
          ]));
      expect(args[2], false);
      expect((args[3] as InternalQueryParameters).where, isEmpty);
      expect(args[5], true);
      expect(args[6], ListenSource.defaultSource);
      requests.add(path);
      final id = 'stage6-${requests.length}';
      final event = 'plugins.flutter.io/firebase_firestore/query/$id';
      _channels.add(event);
      _messenger.setMockMethodCallHandler(MethodChannel(event, _codec),
          (call) async {
        if (call.method == 'listen') {
          _active[event] = path;
        } else {
          expect(call.method, 'cancel');
          _active.remove(event);
        }
        return null;
      });
      return [id];
    });
    addTearDown(() {
      _messenger.allMessagesHandler = guard;
      _messenger.setMockMessageHandler(_host, null);
      for (final channel in _channels) {
        _messenger.setMockMessageHandler(channel, null);
      }
      expect(_active, isEmpty);
    });
  }

  void emit(String path, Map<String, Map<String, dynamic>> docs,
      {bool cache = false, bool pending = false}) {
    final metadata =
        InternalSnapshotMetadata(hasPendingWrites: pending, isFromCache: cache);
    final envelope =
        _codec.encodeSuccessEnvelope(InternalQuerySnapshot(documents: [
      for (final entry in docs.entries)
        InternalDocumentSnapshot(
            path: '$path/${entry.key}', data: entry.value, metadata: metadata)
    ], documentChanges: [], metadata: metadata));
    final targets = _active.entries.where((entry) => entry.value == path);
    expect(targets, hasLength(1));
    for (final target in targets) {
      _messenger.handlePlatformMessage(target.key, envelope, (_) {});
    }
  }
}
