import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NoCommentedOutCode();

  /// A violation that covers [comment], a comment of one line, which starts
  /// at [line]:[column].
  Matcher reportedAt(int line, int column, String comment) => isViolationOf(
    'no_commented_out_code',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + comment.length,
    ),
  );

  /// A violation that covers a comment of several lines, from
  /// [startLine]:[startColumn] up to [endLine]:[endColumn].
  Matcher reportedBetween(
    int startLine,
    int startColumn,
    int endLine,
    int endColumn,
  ) => isViolationOf(
    'no_commented_out_code',
    ViolationRange(
      startLine: startLine,
      startColumn: startColumn,
      endLine: endLine,
      endColumn: endColumn,
    ),
  );

  group('no_commented_out_code declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'no_commented_out_code');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
    });

    test('no rule parameter beyond the common two', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude'],
      );
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(
        rule.documentationAddress.pathSegments.last,
        'no_commented_out_code',
      );
    });
  });

  group('no_commented_out_code reports', () {
    test('a single commented-out statement, the whole comment, with '
        'the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
void save(List<String> names) {
  // names.sort();
  store(names);
}

void store(List<String> names) {}
''');

      expect(violations, [reportedAt(2, 3, '// names.sort();')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('consecutive comment lines that are one piece of code, as '
        'one violation from the first line to the last', () async {
      final violations = await violationsOf(rule, '''
int total(List<int> prices) {
  var sum = 0;
  // for (final price in prices) {
  //   sum += price;
  // }
  return sum;
}
''');

      expect(violations, [reportedBetween(3, 3, 5, 7)]);
    });

    test('several statements on consecutive comment lines as one '
        'violation', () async {
      final violations = await violationsOf(rule, '''
void run() {
  // start();
  // stop();
  //
  // report();
}

void start() {}

void stop() {}

void report() {}
''');

      expect(violations, [reportedBetween(2, 3, 5, 15)]);
    });

    test('a block comment that is code, on one line and on several', () async {
      final violations = await violationsOf(rule, '''
int twice(int value) {
  /* final doubled = value * 2; */
  return value + value;
}

/*
int thrice(int value) {
  return value * 3;
}
*/
''');

      expect(violations, [
        reportedAt(2, 3, '/* final doubled = value * 2; */'),
        reportedBetween(6, 1, 10, 3),
      ]);
    });

    test('an end-of-line comment after code that is code itself, '
        'apart from the comment lines below it', () async {
      final violations = await violationsOf(rule, '''
int next(int value) {
  final step = 1; // final step = 2;
  // return value - step;
  return value + step;
}
''');

      expect(violations, [
        reportedAt(2, 19, '// final step = 2;'),
        reportedAt(3, 3, '// return value - step;'),
      ]);
    });

    test('a commented-out directive, declaration and member of a '
        'class', () async {
      final violations = await violationsOf(rule, '''
// import 'dart:math';

// const limit = 10;

class Counter {
  Counter(this.value);

  // Counter.zero() : value = 0;

  int value;

  // static const start = 0;

  // @override
  // String toString() => 'Counter';

  // int get next => value + 1;
}

// class Unused {}
''');

      expect(violations, [
        reportedAt(1, 1, "// import 'dart:math';"),
        reportedAt(3, 1, '// const limit = 10;'),
        reportedAt(8, 3, '// Counter.zero() : value = 0;'),
        reportedAt(12, 3, '// static const start = 0;'),
        reportedBetween(14, 3, 15, 37),
        reportedAt(17, 3, '// int get next => value + 1;'),
        reportedAt(20, 1, '// class Unused {}'),
      ]);
    });

    test('a commented-out static method, operator and static getter in '
        'whose body the first line with a bracket after a word starts with '
        'a keyword', () async {
      final violations = await violationsOf(rule, '''
class Probe {
  // static void report(int count) {
  //   if (count > 0) {
  //     print(count);
  //   }
  // }

  // bool operator ==(Object other) {
  //   if (other is Probe) return true;
  //   return false;
  // }

  // static int get first {
  //   for (;;) {}
  // }
}
''');

      expect(violations, [
        reportedBetween(2, 3, 6, 7),
        reportedBetween(8, 3, 11, 7),
        reportedBetween(13, 3, 15, 7),
      ]);
    });

    test('commented-out code directly above a documentation comment', () async {
      final violations = await violationsOf(rule, '''
// void start() {}
/// Stops what was started.
void stop() {}
''');

      expect(violations, [reportedAt(1, 1, '// void start() {}')]);
    });

    test('commented-out code with a blank line left in it, as one '
        'violation over the blank line', () async {
      final violations = await violationsOf(rule, '''
// void reset(List<int> values) {
//   values.clear();

//   values.add(0);
// }

void keep() {}
''');

      expect(violations, [reportedBetween(1, 1, 5, 5)]);
    });

    test('a commented-out class of hundreds of members with a blank line '
        'left between each, as one violation', () async {
      final violations = await violationsOf(
        rule,
        [
          'void run() {}',
          '// class Steps {',
          for (var step = 0; step < 300; step++) ...[
            '',
            '//   void step$step() { run(); }',
          ],
          '',
          '// }',
          '',
        ].join('\n'),
      );

      expect(violations, [reportedBetween(2, 1, 604, 5)]);
    });

    test('commented-out code with a blank line left in it and a bracket '
        'in a string that has no partner there', () async {
      final violations = await violationsOf(rule, '''
// void open(StringBuffer text) {
//   text.write('(');

//   text.write("[{");
// }

void keep() {}
''');

      expect(violations, [reportedBetween(1, 1, 5, 5)]);
    });

    test('two pieces of commented-out code that a blank line '
        'separates, each as a violation of its own', () async {
      final violations = await violationsOf(rule, '''
void run() {
  // start();

  // stop();
}

void start() {}

void stop() {}
''');

      expect(violations, [
        reportedAt(2, 3, '// start();'),
        reportedAt(4, 3, '// stop();'),
      ]);
    });

    test('statements that need a function of their kind around them: '
        'await, return, yield, break and continue', () async {
      final violations = await violationsOf(rule, '''
Future<int> load() async {
  // final cached = await read();
  // return cached;
  return 0;
}

Future<int> read() async => 0;

Iterable<int> numbers() sync* {
  // yield 1;
  yield 2;
}

int firstNegative(List<int> values) {
  var found = 0;
  for (final value in values) {
    // if (value == 0) continue;
    // if (value < 0) break;
    found = value;
  }
  return found;
}
''');

      expect(violations, [
        reportedBetween(2, 3, 3, 20),
        reportedAt(10, 3, '// yield 1;'),
        reportedBetween(17, 5, 18, 29),
      ]);
    });

    test('commented-out code that has a comment of its own, and code '
        'that holds a web address in a string', () async {
      final violations = await violationsOf(rule, '''
void run() {
  // start(); // too early here
  open('https://example.com');
  // open('https://example.com/old');
}

void start() {}

void open(String address) {}
''');

      expect(violations, [
        reportedAt(2, 3, '// start(); // too early here'),
        reportedAt(4, 3, "// open('https://example.com/old');"),
      ]);
    });

    test('commented-out code above the justification of a '
        'suppression and below the suppression, and neither of '
        'those two', () async {
      final violations = await violationsOf(rule, '''
int run() {
  // start();
  // The value is read by the debugger only.
  // ignore: unused_local_variable
  // final value = 1;
  return 0;
}

void start() {}
''');

      expect(violations, [
        reportedAt(2, 3, '// start();'),
        reportedAt(5, 3, '// final value = 1;'),
      ]);
    });
  });

  group('no_commented_out_code does not report', () {
    test('prose', () async {
      final violations = await violationsOf(rule, '''
// Sorts the names before they are stored, so that the file is stable.
void save() {}

/* The order matters here: the header comes first. */
int header() => 0; // the first line

/*
  A longer note, on several lines; it ends with a semicolon;
*/
int footer() => 0;
''');

      expect(violations, isEmpty);
    });

    test('a documentation comment, with or without a code sample in '
        'it, and the comment lines that go on directly below one', () async {
      final violations = await violationsOf(rule, '''
/// Stores the names.
///
/// ```dart
/// store(names);
/// ```
///
///     store(names);
void store(List<String> names) {}

/// store(names);
void keep(List<String> names) {}

/**
 * store(names);
 */
void hold(List<String> names) {}

/** store(names); */
void have(List<String> names) {}

/// Keeps the arguments on lines of their own, as in:
//
//     store(
//       names,
//     );
void format(List<String> names) {}
''');

      expect(violations, isEmpty);
    });

    test('a suppression and its justification, also where the '
        'justification reads as code', () async {
      final violations = await violationsOf(rule, '''
int run() {
  // value.toString();
  // ignore: unused_local_variable
  final value = 1;

  // other.toString();
  final other = 2; // ignore: unused_local_variable

  /* third.toString(); */
  // ignore: unused_local_variable
  final third = 3;
  return 0;
}

// ignore_for_file: unused_element
''');

      expect(violations, isEmpty);
    });

    test('a web address, alone, in a sentence and above a line of '
        'code', () async {
      final violations = await violationsOf(rule, '''
// https://dart.dev/effective-dart/documentation
void guide() {}

// See https://example.com/issues/42; the fix is not released.
void workaround() {}

// https://example.com/issues/43
// workaround();
void other() {}
''');

      expect(violations, isEmpty);
    });

    test('a licence header', () async {
      final violations = await violationsOf(rule, '''
// Copyright (c) 2026 The Example Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

/*
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 */

// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.

// SPDX-License-Identifier: MIT

void run() {}
''');

      expect(violations, isEmpty);
    });

    test('a marker comment such as a to-do note, also one that reads '
        'as code and one above a line of code', () async {
      final violations = await violationsOf(rule, '''
void run() {
  // TODO: start();
  start();
  // FIXME(ali): stop();
  start();
  // TODO start();
  start();
  // HACK later;
  start();
  // NOTE: the next call is start();
  start();
  // TODO: bring the call back.
  // start();
  /* TODO: start(); */
}

void start() {}
''');

      expect(violations, isEmpty);
    });

    test('a comment that is code only in part', () async {
      final violations = await violationsOf(rule, '''
void run() {
  // The old call was start(); it lost the first event.
  start();

  // Replaced by the scheduler:
  // start();
  start();

  // start();
  // came too early here.
  start();

  /* Before: start(); */
}

void start() {}
''');

      expect(violations, isEmpty);
    });

    test('prose that reads as Dart: a label, an abbreviation, a word '
        'in the place of a type, a method with no body, and a '
        'statement that only reads a value', () async {
      final violations = await violationsOf(rule, '''
void run(int value) {
  // was: start();
  start();
  // e.g. start();
  start();
  // was value = 1;
  start();
  // see below;
  start();
  // Call start();
  start();
  // value == 0;
  start();
  // done;
  start();
}

void start() {}
''');

      expect(violations, isEmpty);
    });

    test('code that is not whole: an expression, an argument, an '
        'element, a lone bracket, half of a block, and the end of '
        'one function with the start of the next', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  // start()
  start();
  // }
  start();
  if (ready) {
    start();
    // } else {
    //   stop();
  }
  stop(
    1,
    // 2,
  );
  // case 3: stop(3);
  // else { start(); }
}

//   start();
// }
//
// void pause() {
//   stop(4);

List<int> values() => [
  1,
  // 2,
];

void start() {}

void stop(int code, [int other = 0]) {}
''');

      expect(violations, isEmpty);
    });

    test('a commented-out comment, an empty comment, a line of marks '
        'and a lone semicolon', () async {
      final violations = await violationsOf(rule, '''
void run() {
  // // start();
  //
  // ----------------
  // ================
  start();
  // ;
  start();
  /* */
  /**/
}

void start() {}
''');

      expect(violations, isEmpty);
    });

    test('a run that leaves a bracket open and is not completed over '
        'blank lines only, and a run that leaves none open', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  // if (ready) {
  start();
  // }

  // if (ready) {

  /// A note between the two.

  //   start();
  // }

  // if (ready) {

  // and then nothing.
}

int count(List<int> values) {
  // final twice = values.length

  //     * 2;
  return values.length;
}

void start() {}
''');

      expect(violations, isEmpty);
    });

    test('hundreds of runs that each leave a bracket open, with a blank '
        'line between each, and judges them in a time that grows with '
        'their number', () async {
      final watch = Stopwatch()..start();
      final violations = await violationsOf(
        rule,
        [
          'void run() {}',
          for (var run = 0; run < 400; run++) ...['', '// run($run;'],
          '',
        ].join('\n'),
      );

      expect(violations, isEmpty);
      // Joining every run with all that follow it, and parsing the whole at
      // each join, took a minute for these.
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    });

    test('code with a blank line left in it, once the runs of the file have '
        'joined all that a file of its length may join', () async {
      final violations = await violationsOf(
        rule,
        [
          for (var run = 0; run < 100; run++) ...['// run($run;', ''],
          'void run() {}',
          '',
          '// void reset(List<int> values) {',
          '//   values.clear();',
          '',
          '//   values.add(0);',
          '// }',
          '',
        ].join('\n'),
      );

      expect(violations, isEmpty);
    });

    test('a comment that nests deeper than a parser can follow: a sum of '
        'thousands of terms, type arguments thousands deep and thousands '
        'of signs before a number', () async {
      final violations = await violationsOf(
        rule,
        [
          'void run() {}',
          '// total = ${'1 + ' * 5000}1;',
          '',
          '// ${'List<' * 5000}int${'>' * 5000} values;',
          '',
          '// total = ${'-' * 20000}1;',
          '',
        ].join('\n'),
      );

      expect(violations, isEmpty);
    });

    test('a block comment in which a frame of stars stands before '
        'the code', () async {
      final violations = await violationsOf(rule, '''
/*
 * void run() {
 *   start();
 * }
 */
void start() {}
''');

      expect(violations, isEmpty);
    });
  });

  group("no_commented_out_code, in assay's engine,", () {
    test('is silenced by a justified suppression directly above the '
        'comment', () async {
      final violations = await violationsOf(rule, '''
void run() {
  // The call comes back when the scheduler is in.
  // ignore: assay/no_commented_out_code
  // start();

  // stop();
}

void start() {}

void stop() {}
''');

      expect(violations, [reportedAt(6, 3, '// stop();')]);
    });
  });
}
