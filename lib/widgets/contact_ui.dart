import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/auth_service.dart';
import '../core/firebase_boot.dart';
import '../core/lang.dart';
import '../core/prefs.dart';
import '../data/remote/connection_repo.dart';
import '../data/remote/contact_repo.dart';
import '../screens/profile_gate.dart';

bool contactOwnerIsCurrent(BuildContext context, String uid) =>
    FirebaseBoot.ready &&
    ProfileSessionScope.of(context)?.uid == uid &&
    AuthService.instance.user?.uid == uid &&
    Prefs.instance.activeUid == uid;

bool canWriteContacts(BuildContext context, String uid) =>
    contactOwnerIsCurrent(context, uid) &&
    ProfileSessionScope.of(context)?.canUseSocial == true;

String contactUserError(Object error) => switch (error) {
      ContactUnconfirmedException() =>
        tr('저장 결과가 아직 확인되지 않았어요. 취소된 것은 아니에요. 같은 요청으로 다시 확인해 주세요.'),
      ContactPendingException() =>
        tr('이전 저장 결과를 먼저 확인해 주세요. 지금 입력한 내용은 아직 저장하지 않았어요.'),
      ContactConflictException() =>
        tr('서버 정보가 변경되어 이 요청을 적용할 수 없어요. 서버 정보 유지 여부를 직접 선택해 주세요.'),
      ContactLocalException() =>
        tr('기기의 저장 대기 기록을 읽거나 저장하지 못했어요. 원본을 보존하며, 계속되면 고객지원에 문의해 주세요.'),
      FormatException() => tr('입력 정보의 형식을 확인해 주세요. 입력한 내용은 유지됩니다.'),
      InviteException(reason: InviteFailure.responseUnknown) =>
        tr('요청 결과 확인 중이에요. 취소된 것은 아니니 연결 상태를 다시 확인해 주세요.'),
      InviteException(reason: InviteFailure.generationChanged) =>
        tr('연결 정보가 변경됐어요. 인연 목록을 새로 확인하고 다시 해제를 선택해 주세요.'),
      InviteException() => error.message,
      _ => tr('요청 결과를 확인하지 못했어요. 계정과 네트워크 상태를 확인해 주세요.'),
    };

/// 한국어 원문. `const` 문맥(다른 화면의 const SnackBar·테스트)에서 쓰던 이름이라 남겨 둔다.
/// 화면에 띄울 때는 지금 언어로 바꾼 [contactSupersededMessage]를 쓴다.
const contactSupersededNotice = '이미 삭제되어 이전 요청을 적용하지 않음';

/// [contactSupersededNotice]를 지금 언어로.
String get contactSupersededMessage => tr('이미 삭제되어 이전 요청을 적용하지 않음');

/// Auth and local account changes must hide private content even while offline.
class ContactOwnerView extends StatefulWidget {
  const ContactOwnerView({super.key, required this.uid, required this.builder});
  final String uid;
  final Widget Function(BuildContext context, bool canWrite) builder;

  @override
  State<ContactOwnerView> createState() => _ContactOwnerViewState();
}

class _ContactOwnerViewState extends State<ContactOwnerView> {
  late final Stream<User?>? _auth =
      FirebaseBoot.ready ? AuthService.instance.authState : null;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
        stream: _auth,
        builder: (context, auth) => ValueListenableBuilder<int>(
          valueListenable: Prefs.instance.profileChanges,
          builder: (context, _, child) {
            if (auth.hasError || !contactOwnerIsCurrent(context, widget.uid)) {
              return const SizedBox.shrink();
            }
            return widget.builder(
                context, canWriteContacts(context, widget.uid));
          },
        ),
      );
}
