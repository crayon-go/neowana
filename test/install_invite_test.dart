import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:neowana/core/install_invite.dart';
import 'package:neowana/core/prefs.dart';
import 'package:neowana/screens/compat_screen.dart';
import 'package:neowana/screens/inyeon/invite_screen.dart';

import 'record_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final invite = InstallInvite.instance;

  setUp(() async {
    RecordPreferencesFake({}).install();
    await Prefs.init();
    invite.reset();
  });

  String referrerOf(String link) =>
      Uri.parse(link).queryParameters['referrer']!;

  test('store link carries the invite code through the Play referrer', () {
    final link = InstallInvite.storeLink(source: 'invite', invite: 'GHJKLM');
    expect(Uri.parse(link).queryParameters['id'], 'com.mintchoco.neowana');
    expect(referrerOf(link), 'utm_source=invite&invite=GHJKLM');
    expect(InstallInvite.parse(referrerOf(link)), 'GHJKLM');
    expect(
      referrerOf(InstallInvite.storeLink(source: 'compat_share')),
      'utm_source=compat_share',
    );
  });

  test('only well-formed codes survive parsing', () {
    expect(InstallInvite.parse(null), isNull);
    expect(
      InstallInvite.parse('utm_source=google-play&utm_medium=organic'),
      isNull,
    );
    expect(InstallInvite.parse('invite=ghjklm'), 'GHJKLM');
    expect(InstallInvite.parse('invite=GHJKL0'), isNull, reason: '0 excluded');
    expect(InstallInvite.parse('invite=GHJ'), isNull);
    expect(InstallInvite.parse('invite=%E0%A4%A'), isNull);
  });

  test('capture reads the referrer once per install', () async {
    var reads = 0;
    Future<String?> read() async {
      reads++;
      return 'utm_source=invite&invite=GHJKLM';
    }

    await invite.capture(read: read);
    expect(invite.pending.value, 'GHJKLM');
    expect(Prefs.instance.installInvite, 'GHJKLM');
    invite.reset();
    await invite.capture(read: read);
    expect(reads, 1);
    expect(invite.pending.value, 'GHJKLM', reason: 'restored from storage');

    await invite.consume();
    expect(invite.pending.value, isNull);
    await invite.capture(read: read);
    expect(invite.pending.value, isNull);
    expect(reads, 1);
  });

  test('a failed read is retried on the next launch', () async {
    await invite.capture(read: () async => throw StateError('unavailable'));
    expect(Prefs.instance.installInvite, isNull);
    await invite.capture(read: () async => 'invite=GHJKLM');
    expect(invite.pending.value, 'GHJKLM');
  });

  test('organic installs store an empty marker', () async {
    await invite.capture(
      read: () async => 'utm_source=google-play&utm_medium=organic',
    );
    expect(Prefs.instance.installInvite, '');
    expect(invite.pending.value, isNull);
    expect(invite.takeLanding(), isFalse);
  });

  test(
    'a newer direct invite wins over a late Play response and saved marker',
    () async {
      final read = Completer<String?>();
      final capture = invite.capture(read: () => read.future);
      invite.receiveLink('invite=ABCDEF');
      read.complete('invite=GHJKLM');
      await capture;
      expect(invite.pending.value, 'ABCDEF');
      expect(
        Prefs.instance.installInvite,
        'GHJKLM',
        reason: 'Installation provenance retained',
      );
      await invite.capture();
      expect(
        invite.pending.value,
        'ABCDEF',
        reason: 'Saved install also cannot replace current link',
      );
    },
  );

  test('an invited install lands on the Inyeon tab only once', () async {
    await invite.capture(read: () async => 'invite=GHJKLM');
    expect(invite.takeLanding(), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(Prefs.instance.installInviteLanded, isTrue);
    expect(invite.takeLanding(), isFalse);
  });

  test('share texts include an install link', () {
    final inviteText = inviteShareText('하늘', 'GHJKLM');
    expect(inviteText, contains('[GHJKLM]'));
    expect(
      inviteText,
      contains(InstallInvite.storeLink(source: 'invite', invite: 'GHJKLM')),
    );
    final compat = compatShareText('하늘', '가람', 82);
    expect(compat, startsWith('하늘 · 가람 궁합 82점'));
    expect(compat, contains(InstallInvite.storeLink(source: 'compat_share')));
  });
}
