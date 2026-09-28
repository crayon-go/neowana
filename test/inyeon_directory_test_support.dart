// Actual repositories and FlutterFire decoding, with an offline native endpoint.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/inyeon_theme.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/core/profile_session.dart';
import 'package:neowana/core/theme.dart';
import 'package:neowana/core/today.dart';
import 'package:neowana/data/birth_date.dart';
import 'package:neowana/data/profile.dart';
import 'package:neowana/data/remote/user_repo.dart';
import 'package:neowana/data/saju_card.dart';
import 'package:neowana/screens/inyeon/map_screen.dart';
import 'package:neowana/screens/profile_gate.dart';
import 'package:neowana/screens/root_shell.dart';

import 'auth_deletion_test_support.dart';
import 'invite_connection_test_support.dart';
import 'record_test_support.dart';

const exportInyeonStage5 = bool.fromEnvironment('EXPORT_INYEON_STAGE5');
final directoryDate = DateTime(2026, 9, 20);
const directoryMe = Profile.fromBirthDate(
    name: '나', birth: BirthDate(1990, 3, 22), gender: Gender.unspecified);

Profile directoryPerson(String name, {int year = 1993, int month = 7}) =>
    Profile.fromBirthDate(
        name: name,
        birth: BirthDate(year, month, 15),
        gender: Gender.unspecified);

Map<String, dynamic> directoryLink(Profile profile) => {
      'name': profile.name,
      'card': SajuCard.of(profile).toJson(),
    };

class DirectoryIdentity extends DeletionMocks {
  late final _directoryAuth = DirectoryAuth(this);
  @override
  DirectoryAuth get auth => _directoryAuth;
}

class DirectoryAuth extends MockDeletionAuth {
  DirectoryAuth(super.mocks);
  final changes = StreamController<UserPlatform?>.broadcast(sync: true);
  @override
  Stream<UserPlatform?> authStateChanges() => changes.stream;
}

class DirectoryProfileRepo extends UserRepo {
  DirectoryProfileRepo(this.db);
  final RepoFirestoreMocks db;
  final fetches = <String>[];
  bool offline = false;

  @override
  Future<RemoteProfile> fetchProfile(String expectedUid) async {
    fetches.add(expectedUid);
    if (offline) throw TimeoutException('controlled offline profile');
    return RemoteProfile.fromData(db.docs['users/$expectedUid']);
  }

  @override
  Future<RemoteProfile> saveProfile(Profile profile,
          {required String expectedUid,
          required int expectedRevision,
          Map<String, dynamic>? expectedRaw,
          bool allowCreate = false}) =>
      db.identity.reject('unexpected profile save');
}

/// Only query subscriptions are added to the existing strict native guard.
/// All snapshots traverse Pigeon -> QuerySnapshot -> production fromDoc parsers.
class DirectorySnapshots {
  static const links = 'users/actor/links';
  static const contacts = 'users/actor/contacts';
  static const _host =
      'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.querySnapshot';
  static const _codec = StandardMethodCodec(PigeonCodec());
  final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final requests = <String>[];
  final cancellations = <String>[];
  final _channels = <String>{};
  final _active = <String, String>{};

  void install() {
    final guard = _messenger.allMessagesHandler!;
    _messenger.allMessagesHandler = (channel, handler, message) {
      if (channel == _host || _channels.contains(channel)) {
        if (handler == null) throw StateError('Missing snapshot handler');
        return handler(message);
      }
      return guard(channel, handler, message);
    };
    const channel = BasicMessageChannel<Object?>(_host, PigeonCodec());
    _messenger.setMockDecodedMessageHandler(channel, (message) async {
      final args = message! as List;
      expect((args[0] as FirestorePigeonFirebaseApp).appName, '[DEFAULT]');
      final path = args[1] as String;
      expect(path, isIn([links, contacts]));
      expect(args[2], false);
      final query = args[3] as InternalQueryParameters;
      expect(query.where, isEmpty);
      expect(query.limit, isNull);
      expect((args[4] as InternalGetOptions).source, Source.serverAndCache);
      expect(args[5], true);
      expect(args[6], ListenSource.defaultSource);
      requests.add(path);
      final id = 'directory-${requests.length}';
      final event = 'plugins.flutter.io/firebase_firestore/query/$id';
      _channels.add(event);
      _messenger.setMockMethodCallHandler(MethodChannel(event, _codec),
          (call) async {
        if (call.method == 'listen') {
          _active[event] = path;
        } else {
          expect(call.method, 'cancel');
          _active.remove(event);
          cancellations.add(path);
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
      expect(_active, isEmpty, reason: 'Unmount must cancel native listeners');
    });
  }

  void emit(String path, Map<String, Map<String, dynamic>> documents) {
    final metadata =
        InternalSnapshotMetadata(hasPendingWrites: false, isFromCache: false);
    _send(
        path,
        _codec.encodeSuccessEnvelope(InternalQuerySnapshot(documents: [
          for (final doc in documents.entries)
            InternalDocumentSnapshot(
                path: '$path/${doc.key}', data: doc.value, metadata: metadata),
        ], documentChanges: [], metadata: metadata)));
  }

  void error(String path) => _send(
      path,
      _codec.encodeErrorEnvelope(
          code: 'unavailable', message: 'controlled snapshot failure'));

  void _send(String path, ByteData envelope) {
    final listeners = _active.entries.where((entry) => entry.value == path);
    expect(listeners, hasLength(1), reason: 'Exactly one active $path source');
    for (final listener in listeners) {
      _messenger.handlePlatformMessage(listener.key, envelope, (_) {});
    }
  }
}

/// Reusable actual-screen harness; no production widget data/auth overrides.
class DirectoryHarness {
  DirectoryHarness(this.identity, {this.profile = directoryMe});
  final DirectoryIdentity identity;
  final Profile profile;
  late RepoFirestoreMocks db;
  late DirectoryProfileRepo profiles;
  late RecordPreferencesFake disk;
  late ProfileSession session;
  final snapshots = DirectorySnapshots();
  final projectionKey = GlobalKey();
  final directoryGeneration = ValueNotifier(0);
  final notificationCalls = <String>[];
  bool allowInviteWrites = false;

  Future<void> install() async {
    withClock(Clock.fixed(directoryDate), Today.instance.refresh);
    db = RepoFirestoreMocks(identity)..install();
    snapshots.install();
    db.docs['users/actor'] = {
      ...profile.toJson(),
      'profileRevision': 1,
      'card': SajuCard.of(profile).toJson(),
      'inviteCode': 'ABCDEF',
    };
    db.docs['inviteCodes/ABCDEF'] = {
      'ownerUid': 'actor',
      'ownerName': profile.name,
      'ownerCard': SajuCard.of(profile).toJson(),
    };
    disk = RecordPreferencesFake({'notify_enabled': false})..install();
    await Prefs.init();
    await Prefs.instance.activateAccount('actor');
    profiles = DirectoryProfileRepo(db);
    session = controlledSession();
    await session.start();
    expect(session.initialized, isTrue);
    expect(session.canUseSocial, isTrue);
    expect(session.uid, 'actor');
    expect(Prefs.instance.activeUid, 'actor');
    expect(Prefs.instance.profile!.toJson(), profile.toJson());
    addTearDown(() {
      session.dispose();
      directoryGeneration.dispose();
      expect(db.batches, isEmpty);
      expect(db.updates, isEmpty);
      final writes = db.transactions.expand((transaction) => transaction);
      if (allowInviteWrites) {
        expect(writes, hasLength(1));
        expect(writes.single.path, 'inviteCodes/ABCDEF');
        expect(RepoFirestoreMocks.data(writes.single), {
          'ownerName': profile.name,
          'ownerCard': SajuCard.of(profile).toJson(),
        });
      } else {
        expect(writes, isEmpty);
      }
    });
  }

  ProfileSession controlledSession() => ProfileSession(
        repo: profiles,
        currentUid: () => identity.auth.currentUser?.uid,
        authChanges: identity.auth.changes.stream.map((user) => user?.uid),
        syncCard: (_) async {},
      );

  Future<void> mount(WidgetTester tester,
      {double width = 390,
      double scale = 1,
      bool root = false,
      ThemeData? theme}) async {
    if (root) {
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const notifications =
          MethodChannel('dexterous.com/flutter/local_notifications');
      messenger.setMockMethodCallHandler(notifications, (call) async {
        notificationCalls.add(call.method);
        switch (call.method) {
          case 'initialize':
            return true;
          case 'requestNotificationsPermission':
            return false;
          case 'cancelAll':
            return null;
          default:
            return identity.reject('notification ${call.method}');
        }
      });
      final guard = messenger.allMessagesHandler!;
      messenger.allMessagesHandler = (channel, handler, message) {
        if (channel == notifications.name && handler != null) {
          return handler(message);
        }
        return guard(channel, handler, message);
      };
      addTearDown(() {
        messenger.allMessagesHandler = guard;
        messenger.setMockMethodCallHandler(notifications, null);
      });
    }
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
        // The route must supply its own A palette, even under a dark app theme.
        theme: theme ?? AppTheme.build(),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: RepaintBoundary(key: projectionKey, child: child!),
        ),
        home: root
            ? RootShell(onProfileChanged: () {})
            : ValueListenableBuilder<int>(
                valueListenable: directoryGeneration,
                builder: (context, generation, _) => Scaffold(
                  backgroundColor: InyeonTheme.background,
                  body: InyeonMapScreen(key: ValueKey(generation)),
                ),
              ),
      ),
    ));
    await tester.pump();
    if (root) {
      // ProfileSession.start initialized the actual account-scoped RecordStore.
      // Exercise Home's delayed notification path entirely through our mock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
    }
  }

  Future<void> ready(WidgetTester tester,
      {Map<String, Map<String, dynamic>> links = const {},
      Map<String, Map<String, dynamic>> contacts = const {},
      bool asList = true}) async {
    snapshots.emit(DirectorySnapshots.links, links);
    snapshots.emit(DirectorySnapshots.contacts, contacts);
    await tester.pumpAndSettle();
    if (asList) await showList(tester);
  }

  /// The tab opens on the map; most checks read the list rows.
  static Future<void> showList(WidgetTester tester) async {
    final toggle = find.byKey(const ValueKey('inyeon-view-list'));
    if (toggle.evaluate().isEmpty) return;
    if (toggle.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
    }
    await tester.tap(toggle.hitTestable());
    await tester.pumpAndSettle();
  }

  void verifyColors(WidgetTester tester, Finder child) {
    final theme = Theme.of(tester.element(child));
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, AppTheme.gold);
    expect(theme.colorScheme.surface, AppTheme.ink);
    expect(theme.colorScheme.onSurface, AppTheme.text);
    expect(theme.textTheme.bodyLarge!.fontFamily, 'Pretendard');
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  static Future<void> loadFonts() async {
    final fonts = FontLoader('Pretendard');
    for (final weight in ['Regular', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/Pretendard-$weight.otf'));
    }
    await fonts.load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  }

  Future<void> capture(WidgetTester tester, String name) async {
    if (!exportInyeonStage5) return;
    await tester.pumpAndSettle();
    final boundary = projectionKey.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        // Export only into the approved new directory, never stage4/archive.
        if (!await Directory('docs').exists()) {
          throw StateError('Expected existing parent docs directory');
        }
        final directory = await Directory('docs/inyeon-stage5').create();
        await File('${directory.path}/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    });
  }
}
