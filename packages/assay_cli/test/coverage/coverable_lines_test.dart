/// Which lines of a Dart source text assay counts as coverable itself, for
/// a file no coverage report lists: the lines the Dart VM reports, as far
/// as the syntax tree tells them. The text is read in memory; the files of
/// the measured table are read from the fixture directory.
library;

import 'dart:io';

import 'package:assay_cli/src/coverage/coverable_lines.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/lcov_report.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';

/// The text of a file of [lines], each ended by a line break.
String _textOf(List<String> lines) => lines.map((line) => '$line\n').join();

/// The coverable lines of the file of [lines], in order.
List<int> _coverableIn(List<String> lines) =>
    coverableLinesOf(_textOf(lines)).toList()..sort();

/// The directory of the measured table: Dart files written for it, and the
/// report `dart test --coverage-path` wrote of them with Dart 3.11.3, the
/// paths in it made relative to the directory. The files are formatted, but
/// for the constructs written over several lines on purpose, which
/// `// dart format off` keeps as they are: where such a construct breaks
/// its lines is what the table measures.
final String _measured = p.join(fixtureProject('coverage'), 'vm_lines');

void main() {
  group('a declaration with code', () {
    test('is coverable at its first line, its annotations included and '
        'its doc comment not', () {
      final lines = [
        '/// Doc.',
        '@pragma("vm:entry-point")',
        'int f() {',
        '  return 1;',
        '}',
        'int',
        '    g() => 1;',
      ];
      expect(_coverableIn(lines), [2, 6]);
    });

    test('is a method, a getter, a setter, an operator, a constructor and '
        'an external one, and not an abstract one', () {
      final lines = [
        'abstract class A {',
        '  A();',
        '  const A.named();',
        '  factory A.make() => B();',
        '  int get value => 1;',
        '  set value(int v) {}',
        '  int operator +(A other) => 1;',
        '  external void outside();',
        '  void abstractMethod();',
        '  int get abstractGetter;',
        '}',
      ];
      expect(_coverableIn(lines), [2, 3, 4, 5, 6, 7, 8]);
    });

    test('is not a redirecting factory constructor, nor a constructor of '
        'an enum or an extension type', () {
      final lines = [
        'class A {',
        '  A();',
        '  factory A.other() = A;',
        '}',
        'enum E {',
        '  a;',
        '  const E();',
        '}',
        'extension type Id(int raw) {',
        '  Id.zero() : this(0);',
        '}',
      ];
      expect(_coverableIn(lines), [2]);
    });

    test('is a top-level or static variable whose initializer is more than '
        'a plain literal, and no instance field', () {
      final lines = [
        'final a = 1;',
        "var b = 'text';",
        'final c = -1;',
        'final d = DateTime.now();',
        'const e = [1];',
        'class A {',
        '  static final f = <String>[];',
        '  static int g = 0;',
        '  final h = DateTime.now();',
        '  late final i = h.year;',
        '}',
      ];
      expect(_coverableIn(lines), [3, 4, 7]);
    });

    test('is a closure in an instance field that is not late', () {
      final lines = [
        'class A {',
        '  final f = () {',
        '    print(1);',
        '  };',
        '  late final g = () {',
        '    print(2);',
        '  };',
        '}',
      ];
      expect(_coverableIn(lines), [2, 3]);
    });
  });

  group('in the code, a line', () {
    test('is coverable with a call, an operator that is a call, a read '
        'through a dot or an index, and an allocation', () {
      final lines = [
        'int f(List<int> list, int x, Object o) {',
        '  print(x);',
        '  final y = x + 1;',
        '  final z = list.length;',
        '  final w = list[0];',
        '  final v = [x];',
        '  final u = <String, int>{};',
        '  final t = -x;',
        '  x++;',
        '  x += 2;',
        '  final s = o is int;',
        '  return y;',
        '}',
      ];
      expect(_coverableIn(lines), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]);
    });

    test('is not coverable with a local, a literal, a constant, a '
        'comparison with null, `&&`, `||`, `??`, `!`, a cast or a '
        'return', () {
      final lines = [
        'int f(int? x, bool a, bool b, Object o) {',
        '  var i = 0;',
        '  if (x != null) {}',
        '  final c = a && b || !a;',
        '  final d = x ?? 0;',
        '  final e = x!;',
        '  final g = o as int;',
        '  final h = <int>{};',
        '  final k = (1, 2);',
        '  const l = [1];',
        '  i = 1;',
        '  return d;',
        '}',
      ];
      expect(_coverableIn(lines), [1]);
    });

    test('is coverable with a member of `this` read or written by its bare '
        'name in an instance member, and not with a local name, a static '
        'member or a top-level declaration', () {
      final lines = [
        'int top = 0;',
        'class A {',
        '  int field = 0;',
        '  static int shared = 0;',
        '  void m(int parameter) {',
        '    final local = 1;',
        '    print(',
        '      field,',
        '    );',
        '    field = 2;',
        '    final tornOff = m;',
        '    local;',
        '    parameter;',
        '    shared;',
        '    top;',
        '  }',
        '}',
      ];
      expect(_coverableIn(lines), [5, 7, 8, 10, 11]);
    });

    test('is coverable at each line of a chain of calls and of a '
        'cascade', () {
      final lines = [
        'void f(String text) {',
        '  text',
        '      .trim()',
        '      .toUpperCase();',
        '  StringBuffer()',
        "    ..write('a')",
        "    ..write('b');",
        '}',
      ];
      expect(_coverableIn(lines), [1, 3, 4, 5, 6, 7]);
    });

    test('is coverable at each element of a list with a for, an if or a '
        'spread among them, a constant one not', () {
      final lines = [
        'List<Object> f(List<int> list, bool flag) => [',
        '  for (final e in list) e,',
        '  if (flag) 1,',
        '  ...list,',
        '  const Object(),',
        '];',
      ];
      expect(_coverableIn(lines), [1, 2, 3, 4]);
    });

    test('is coverable with a string interpolation at its last line, and '
        'with adjacent strings that hold one at the token before them', () {
      final lines = [
        'void f(String name) {',
        r"  final a = 'a ${",
        "      name} b';",
        '  print(',
        r"    'x $name'",
        "    'y',",
        '  );',
        '}',
      ];
      expect(_coverableIn(lines), [1, 3, 4]);
    });

    test('is coverable with await, the condition of an assertion, a loop '
        'over elements, a catch for a type, and a pattern that tests a '
        'value', () {
      final lines = [
        'Future<void> f(Stream<int> s, Object? o, List<int> list) async {',
        '  await for (final e in s) {}',
        '  assert(',
        '    o == 1,',
        '  );',
        '  try {',
        '  } on StateError {',
        '  } on Object catch (e) {',
        '  }',
        '  switch (o) {',
        '    case 1:',
        '    case int():',
        '    case null:',
        '    case _:',
        '  }',
        '  final [a, b] = list;',
        '  final (c, d) = (1, 2);',
        '}',
      ];
      expect(_coverableIn(lines), [1, 2, 4, 7, 11, 12, 16]);
    });

    test('is not coverable with a late local variable', () {
      final lines = [
        'void f(String text) {',
        '  late final length = text.length;',
        '}',
      ];
      expect(_coverableIn(lines), [1]);
    });

    test('is not coverable with a comment, an annotation or an empty '
        'line', () {
      final lines = [
        '// A comment calling print(1).',
        '',
        "@Deprecated('old')",
        'class A {}',
      ];
      expect(_coverableIn(lines), isEmpty);
    });
  });

  test('differs from the lines the VM reports in the files of the measured '
      'table by a known few, the lines that coverage-ignore comments take '
      'out set aside', () {
    final report = LcovReport.parse(
      File(p.join(_measured, 'lcov.info')).readAsStringSync(),
    );
    final deviations = <String, Map<String, List<int>>>{};
    var reported = 0;
    for (final record in report.records) {
      final source = File(
        p.join(_measured, record.sourceFile),
      ).readAsStringSync();
      final own = coverableLinesOf(
        source,
      ).difference(linesTakenOut(coverageIgnoresOf(source)));
      final vm = record.hits.keys.toSet();
      reported += vm.length;
      final onlyOwn = own.difference(vm).toList()..sort();
      final onlyVm = vm.difference(own).toList()..sort();
      if (onlyOwn.isEmpty && onlyVm.isEmpty) continue;
      deviations[record.sourceFile] = {
        if (onlyOwn.isNotEmpty) 'only assay': onlyOwn,
        if (onlyVm.isNotEmpty) 'only the VM': onlyVm,
      };
    }
    expect(report.records, hasLength(8));
    expect(reported, 293);
    // A static field initialized lazily, read through the name of its
    // class: the syntax tree does not tell it from one that is not.
    expect(deviations, {
      'lib/members.dart': {
        'only the VM': [65],
      },
    });
  });
}
