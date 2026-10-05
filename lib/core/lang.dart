import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../l10n/ja.dart';

/// 앱이 보여 주는 언어. 한국어가 원문이고, 다른 언어는 원문을 열쇠로 찾아 바꾼다.
enum AppLang {
  ko('ko', 'KR', '한국어'),
  ja('ja', 'JP', '日本語');

  const AppLang(this.code, this.country, this.nativeName);
  final String code;
  final String country;

  /// 언어 고르는 칸에 그 언어로 쓰는 이름.
  final String nativeName;

  Locale get locale => Locale(code, country);

  /// intl 패키지의 로캘 이름(날짜·숫자 형식).
  String get intl => '${code}_$country';

  static AppLang? byCode(String? code) {
    for (final lang in values) {
      if (lang.code == code) return lang;
    }
    return null;
  }

  /// 기기 언어가 일본어면 일본어, 그 밖은 한국어(아직 다른 언어가 없다).
  static AppLang fromLocale(Locale locale) =>
      locale.languageCode == 'ja' ? AppLang.ja : AppLang.ko;
}

/// 지금 언어. 화면 밖(운세 엔진·공유 문구)에서도 써야 해서 BuildContext 대신 전역으로 둔다.
/// 바꾸면 앱 전체를 다시 그린다(`NeowanaApp`).
class L {
  L._();

  static AppLang current = AppLang.ko;

  /// 언어가 바뀌면 앱이 화면을 처음부터 다시 그린다.
  static final changes = ValueNotifier<AppLang>(AppLang.ko);

  static bool get ja => current == AppLang.ja;

  /// 설정에 고른 언어가 없으면 기기 언어를 따른다.
  static AppLang resolve(String? saved, {Locale? device}) =>
      AppLang.byCode(saved) ??
      AppLang.fromLocale(device ?? PlatformDispatcher.instance.locale);

  /// 언어별로 통째로 다른 값(해설 묶음 등)을 고른다. 번역이 없으면 한국어.
  static T pick<T>({required T ko, T? ja}) =>
      current == AppLang.ja && ja != null ? ja : ko;
}

/// 언어를 바꾼다. 날짜·숫자 형식도 함께 따라간다.
void applyLang(AppLang lang) {
  L.current = lang;
  Intl.defaultLocale = lang.intl;
  L.changes.value = lang;
}

/// 앱 이름. 일본어판은 사용자가 고른 「あなたとわたしの運勢」.
String get appName => L.ja ? 'あなたとわたしの運勢' : '너와 나의 운세';

/// 문장 여러 개를 잇는다. 한국어는 띄어쓰기로, 일본어는 「。」 뒤에 빈칸 없이.
String joinSentences(Iterable<String> sentences) =>
    sentences.join(L.ja ? '' : ' ');

/// '병화(丙火)'처럼 이름 뒤에 한자를 붙인다. 일본어는 이름이 이미 한자라 한 번만 쓴다.
String withHanja(String name, String hanja) => L.ja ? hanja : '$name($hanja)';

/// 언어별 문구 묶음. 열쇠는 한국어 원문 그대로다.
const _catalogs = <AppLang, Map<String, String>>{AppLang.ja: jaCatalog};

/// 한국어 원문 [ko]를 지금 언어로 바꾸고 `{이름}` 자리에 [args]를 넣는다.
///
/// - `{name}`: 값을 그대로 넣는다.
/// - `{name|이/가}`: 한국어에서만 값 뒤에 받침에 맞는 조사를 붙인다
///   (받침 있으면 앞, 없으면 뒤). 다른 언어 문구는 조사를 쓰지 않는다.
///
/// 번역이 없으면 한국어 원문이 나간다 — 빠진 문구가 빈칸으로 보이는 것보다 낫다.
String tr(String ko, [Map<String, Object?> args = const {}]) {
  final translated =
      L.current == AppLang.ko ? null : _catalogs[L.current]?[ko];
  // 번역이 없어 원문이 나가면 조사도 한국어대로 붙인다.
  return fillTemplate(translated ?? ko, args, korean: translated == null);
}

final _slot = RegExp(r'\{([A-Za-z_][A-Za-z0-9_]*)(?:\|([^/{}]*)/([^{}]*))?\}');

/// [tr]의 자리 채우기. 테스트가 번역문의 자리 이름을 검사할 때도 쓴다.
String fillTemplate(
  String template,
  Map<String, Object?> args, {
  bool korean = true,
}) {
  if (!template.contains('{')) return template;
  return template.replaceAllMapped(_slot, (m) {
    final name = m.group(1)!;
    if (!args.containsKey(name)) return m.group(0)!;
    final value = '${args[name] ?? ''}';
    final consonant = m.group(2);
    if (consonant == null || !korean) return value;
    return value + josaOf(value, consonant, m.group(3)!);
  });
}

/// 문구 안의 자리 이름들. 원문과 번역문의 자리가 같은지 검사한다.
Set<String> slotsOf(String template) =>
    {for (final m in _slot.allMatches(template)) m.group(1)!};

/// 받침 유무에 따라 조사를 고른다.
///
/// 괄호 안 한자는 앞 음절과 같이 읽으므로 괄호를 떼고 마지막 글자만 본다.
/// 한글이 아니면(숫자·영문) 받침 없는 쪽을 쓴다.
String josaOf(String reading, String afterConsonant, String afterVowel) {
  final plain = reading.replaceAll(RegExp(r'\([^)]*\)$'), '').trimRight();
  if (plain.isEmpty) return afterVowel;
  final code = plain.codeUnitAt(plain.length - 1) - 0xAC00;
  final hasFinal = code >= 0 && code < 11172 && code % 28 != 0;
  return hasFinal ? afterConsonant : afterVowel;
}
