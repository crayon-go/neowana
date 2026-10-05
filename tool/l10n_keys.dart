// 앱 문구(tr 열쇠)를 모으고 검사한다.
//
//   dart run tool/l10n_keys.dart --check          tr()에 원문이 아닌 값을 넘긴 곳을 찾는다
//   dart run tool/l10n_keys.dart --missing ja     일본어 묶음에 없는 열쇠를 줄마다 하나씩
//   dart run tool/l10n_keys.dart --json out.json  열쇠와 쓰인 자리(파일:줄)를 JSON으로
//
// 열쇠는 한국어 원문이다. tr('…') 또는 이어 붙인 문자열 tr('…' '…')만 허용하고,
// $ 끼워 넣기는 쓰지 않는다(값은 {이름} 자리와 두 번째 인자로).
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/features.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

class _Use {
  _Use(this.file, this.line);
  final String file;
  final int line;
  @override
  String toString() => '$file:$line';
}

class _Collector extends RecursiveAstVisitor<void> {
  _Collector(this.file, this.unit);
  final String file;
  final CompilationUnit unit;
  final keys = <String, List<_Use>>{};
  final problems = <String>[];

  int _line(AstNode node) => unit.lineInfo.getLocation(node.offset).lineNumber;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target == null && node.methodName.name == 'tr') {
      final args = node.argumentList.arguments;
      final first = args.isEmpty ? null : args.first;
      final value = _literal(first?.argumentExpression);
      if (value == null) {
        problems.add('$file:${_line(node)}  tr()의 첫 인자가 원문 문자열이 아니에요: '
            '${first?.toSource() ?? '(없음)'}');
      } else {
        keys.putIfAbsent(value, () => []).add(_Use(file, _line(node)));
      }
    }
    super.visitMethodInvocation(node);
  }

  static String? _literal(Expression? e) {
    if (e is SimpleStringLiteral) return e.value;
    if (e is AdjacentStrings) {
      final parts = <String>[];
      for (final s in e.strings) {
        if (s is! SimpleStringLiteral) return null;
        parts.add(s.value);
      }
      return parts.join();
    }
    return null;
  }
}

/// 언어 묶음(lib/l10n/<lang>.dart와 나눠 둔 <lang>_*.dart)의 열쇠.
Set<String> catalogKeys(String lang) {
  final keys = <String>{};
  final files = Directory('lib/l10n').listSync().whereType<File>().where((f) {
    final name = f.uri.pathSegments.last;
    return name == '$lang.dart' ||
        (name.startsWith('${lang}_') && name.endsWith('.dart'));
  });
  for (final f in files) {
    parseFile(
      path: f.absolute.path,
      featureSet: FeatureSet.latestLanguageVersion(),
    ).unit.accept(_MapKeys(keys));
  }
  return keys;
}

class _MapKeys extends RecursiveAstVisitor<void> {
  _MapKeys(this.keys);
  final Set<String> keys;
  @override
  void visitMapLiteralEntry(MapLiteralEntry node) {
    final key = _Collector._literal(node.key);
    if (key != null) keys.add(key);
    super.visitMapLiteralEntry(node);
  }
}

({Map<String, List<_Use>> keys, List<String> problems}) collect() {
  final keys = <String, List<_Use>>{};
  final problems = <String>[];
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.contains('/l10n/'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final unit = parseFile(
      path: f.absolute.path,
      featureSet: FeatureSet.latestLanguageVersion(),
    ).unit;
    final c = _Collector(f.path, unit);
    unit.accept(c);
    problems.addAll(c.problems);
    c.keys.forEach((k, v) => keys.putIfAbsent(k, () => []).addAll(v));
  }
  return (keys: keys, problems: problems);
}

void main(List<String> argv) {
  final r = collect();
  if (argv.contains('--check')) {
    for (final p in r.problems) {
      stderr.writeln(p);
    }
    stdout.writeln('tr 열쇠 ${r.keys.length}개, 문제 ${r.problems.length}곳');
    exit(r.problems.isEmpty ? 0 : 1);
  }
  final missingAt = argv.indexOf('--missing');
  if (missingAt >= 0) {
    final have = catalogKeys(argv[missingAt + 1]);
    final missing = r.keys.keys.where((k) => !have.contains(k)).toList();
    for (final k in missing) {
      stdout.writeln(jsonEncode(k));
    }
    stderr.writeln('없는 열쇠 ${missing.length} / ${r.keys.length}');
    exit(0);
  }
  final jsonAt = argv.indexOf('--json');
  if (jsonAt >= 0) {
    final out = {
      for (final e in r.keys.entries)
        e.key: [for (final u in e.value) '$u'],
    };
    File(argv[jsonAt + 1])
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    stdout.writeln('열쇠 ${out.length}개 → ${argv[jsonAt + 1]}');
    exit(0);
  }
  stdout.writeln('사용법: --check | --missing <lang> | --json <file>');
}
