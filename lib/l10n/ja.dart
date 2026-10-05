import 'ja_ui_1.dart';
import 'ja_ui_2.dart';

/// 일본어 문구. 열쇠는 한국어 원문(`tr()`에 넘기는 글 그대로), 값은 일본어.
///
/// 자리 `{name}`은 원문에 있는 이름만 쓴다(`test/l10n_test.dart`가 검사).
/// 한국어 조사 자리 `{name|이/가}`는 일본어에서 `{name}`으로 쓴다.
/// 화면 문구가 많아 둘로 나눠 둔다(`tool/l10n_keys.dart --missing ja`로 빠진 것 확인).
const jaCatalog = <String, String>{...jaUi1, ...jaUi2};
