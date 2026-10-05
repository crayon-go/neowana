import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';

import 'install_invite.dart';
import 'lang.dart';

/// 카카오톡 공유. 휴대폰 공유창 대신 그림·버튼이 있는 카드 메시지로 보낸다.
///
/// 메시지의 '앱에서 보기'는 설치 링크의 referrer와 같은 질의를 싣고 앱을 연다.
/// 앱이 없으면 카카오가 Play 스토어로 보내는데, 그 길에는 초대코드가 실리지 않으므로
/// '설치하고 보기' 버튼은 referrer가 붙은 스토어 링크를 직접 연다.
class KakaoShare {
  KakaoShare._();

  /// 카카오 디벨로퍼스 앱 1597088의 네이티브 앱 키. 앱에 실려 나가는 공개 값이다.
  static const nativeAppKey = 'e561adc2990ec857ab745cc7906475ca';

  /// 초대 메시지의 그림(그래픽 이미지와 같은 그림). 등록한 웹 도메인 아래에 둔다.
  static const inviteImage =
      'https://crayon-go.github.io/haru-unse-docs/share/kakao_invite.jpg';

  static const _channel = MethodChannel('neowana/kakao_link');
  static bool _ready = false;

  /// 테스트가 카카오톡 설치 여부와 발송을 바꿔 끼운다. 기본은 실제 SDK.
  @visibleForTesting
  static Future<bool> Function()? debugAvailable;
  @visibleForTesting
  static Future<void> Function(KakaoMessage message, Uint8List? image)?
      debugSend;

  /// 앱을 켤 때 한 번. 실패해도 공유는 휴대폰 공유창으로 남는다.
  static Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await KakaoSdk.init(nativeAppKey: nativeAppKey);
      _ready = true;
      receiveKakaoScheme((uri) => _land(uri));
      final initial = await _channel.invokeMethod<String>('initialLink');
      if (initial != null) _land(Uri.parse(initial));
    } catch (_) {
      // SDK를 못 켜면 카카오 버튼만 숨는다.
    }
  }

  static void _land(Uri uri) => InstallInvite.instance.receiveLink(uri.query);

  /// 카카오톡이 깔려 있어 카드 메시지를 보낼 수 있는지.
  static Future<bool> available() async {
    final fake = debugAvailable;
    if (fake != null) return fake();
    // 카카오톡은 한국 메신저다. 다른 언어에서는 휴대폰 공유창(LINE 등)만 쓴다.
    if (L.current != AppLang.ko || !_ready) return false;
    try {
      return await ShareClient.instance.isKakaoTalkSharingAvailable();
    } catch (_) {
      return false;
    }
  }

  /// 카카오톡을 연다. [image]가 있으면 카카오 서버에 올려 카드 그림으로 쓴다.
  static Future<void> send(KakaoMessage message, {Uint8List? image}) async {
    final fake = debugSend;
    if (fake != null) return fake(message, image);
    var imageUrl = message.imageUrl;
    if (image != null) {
      final uploaded = await ShareClient.instance.uploadImage(byteData: image);
      imageUrl = uploaded.infos.original.url;
    }
    await ShareClient.instance.shareDefault(template: message.template(imageUrl));
  }
}

/// 카드 메시지 한 통. 공유 문구에서 그대로 뽑아 휴대폰 공유창과 같은 말을 한다.
@immutable
class KakaoMessage {
  const KakaoMessage({
    required this.title,
    required this.description,
    required this.storeLink,
    required this.params,
    this.imageUrl,
    this.imageSize,
  });

  /// 공유 문구의 첫 줄.
  final String title;

  /// 나머지 줄(링크·앱 있는 사람용 안내 제외). 카카오톡은 두세 줄만 보인다.
  final String description;

  /// referrer가 붙은 스토어 링크. 앱이 없는 사람의 '설치하고 보기'.
  final String storeLink;

  /// 앱을 열 때 넘길 질의(referrer와 같은 키). 받은 앱이 초대코드·도전장을 채운다.
  final Map<String, String> params;

  final String? imageUrl;
  final Size? imageSize;

  /// 공유 문구의 직접 입력 안내 줄 앞부분(지금 언어). 초대 화면·도전장과 같은 문구.
  static String get _directEntryPrefix {
    final line = tr('이미 앱이 있다면 인연 탭에서 초대코드 [{code}]를 입력해 주세요.');
    final slot = line.indexOf('{code}');
    return slot < 0 ? line : line.substring(0, slot);
  }

  static final _link = RegExp(r'https://play\.google\.com/store/apps/details\?\S+');

  /// 앱의 공유 문구에서 만든다. 스토어 링크가 없으면 null(카카오 버튼을 감춘다).
  static KakaoMessage? fromShareText(
    String text, {
    String? imageUrl,
    Size? imageSize,
  }) {
    final match = _link.firstMatch(text);
    if (match == null) return null;
    final storeLink = match.group(0)!;
    final referrer = Uri.parse(storeLink).queryParameters['referrer'] ?? '';
    final params = referrer.isEmpty
        ? <String, String>{}
        : Uri.splitQueryString(referrer);
    final lines = text
        .split('\n')
        .map((line) => line.replaceAll(_link, '').trim())
        // 카카오 메시지는 버튼이 앱을 열어 주므로 직접 입력 안내가 필요 없다.
        .where((line) =>
            line.isNotEmpty &&
            !line.startsWith('이미 앱이 있다면') &&
            !line.startsWith(_directEntryPrefix))
        .toList();
    if (lines.isEmpty) return null;
    return KakaoMessage(
      title: lines.first,
      description: lines.skip(1).join('\n'),
      storeLink: storeLink,
      params: params,
      imageUrl: imageUrl,
      imageSize: imageSize,
    );
  }

  FeedTemplate template(String? image) {
    final open = Link(
      androidExecutionParams: params,
      webUrl: Uri.parse(storeLink),
      mobileWebUrl: Uri.parse(storeLink),
    );
    final install = Link(
      webUrl: Uri.parse(storeLink),
      mobileWebUrl: Uri.parse(storeLink),
    );
    return FeedTemplate(
      content: Content(
        title: title,
        description: description.isEmpty ? null : description,
        imageUrl: image == null ? null : Uri.parse(image),
        imageWidth: imageSize?.width.round(),
        imageHeight: imageSize?.height.round(),
        link: open,
      ),
      buttons: [
        Button(title: tr('앱에서 보기'), link: open),
        Button(title: tr('설치하고 보기'), link: install),
      ],
    );
  }
}
