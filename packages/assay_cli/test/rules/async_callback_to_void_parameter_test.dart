import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AsyncCallbackToVoidParameter();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'async_callback_to_void_parameter',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('async_callback_to_void_parameter declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'async_callback_to_void_parameter');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('async_callback_to_void_parameter reports', () {
    test('an async closure with an await outside a try given to a Timer, '
        'with the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

Future<void> save() async {}

Timer later() => Timer(Duration.zero, () async {
  await save();
});
''');

      expect(violations, [reportedAt(5, 39, '() async')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a closure given by name to listen, given to addListener, one with '
        'an await in a try with only a finally block or in a catch clause, '
        'and one with an await for', () async {
      final violations = await violationsOf(rule, '''
import 'package:flutter/foundation.dart';

Future<void> save(int value) async {}

void run(Stream<int> values, ChangeNotifier notifier) {
  values.listen(null, onDone: () async {
    try {
      await save(0);
    } finally {
      print('done');
    }
  });
  notifier.addListener(() async {
    try {
      print('changed');
    } on Exception {
      await save(1);
    }
  });
  values.listen((value) async {
    await for (final other in values) {
      print(other);
    }
  });
}
''', placed: const Placed(usesFlutter: true));

      expect(violations, [
        reportedAt(6, 31, '() async'),
        reportedAt(13, 24, '() async'),
        reportedAt(20, 17, '(value) async'),
      ]);
    });
  });

  group('async_callback_to_void_parameter does not report', () {
    test('a closure whose every await is inside a try with a catch clause, '
        'one with no await, and one whose await is inside a closure of its '
        'own', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

Future<void> save() async {}

void run(Stream<int> values) {
  values.listen((value) async {
    try {
      await save();
    } on Exception catch (error) {
      print(error);
    }
  });
  values.listen((value) async => print(value));
  values.listen((value) async {
    final later = () async => await save();
    unawaited(later());
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a parameter whose function returns a future, FutureOr or dynamic, '
        'a closure that is not async, and an async generator', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

Future<void> save() async {}

void waits(Future<void> Function() work) {}

void either(FutureOr<void> Function() work) {}

void loose(dynamic Function() work) {}

void stream(Stream<int> Function() make) {}

void run(Stream<int> values) {
  waits(() async => await save());
  either(() async => await save());
  loose(() async => await save());
  stream(() async* {
    yield await values.first;
  });
  values.listen((value) => unawaited(save()));
}
''');

      expect(violations, isEmpty);
    });

    test('a closure given to the constructor of a Flutter widget and to '
        'forEach', () async {
      final violations = await violationsOf(rule, '''
import 'package:flutter/widgets.dart';

Future<void> save(int value) async {}

Widget button(List<int> values) {
  values.forEach((value) async {
    await save(value);
  });
  return GestureDetector(
    onTap: () async {
      await save(0);
    },
  );
}
''', placed: const Placed(usesFlutter: true));

      expect(violations, isEmpty);
    });
  });

  group("async_callback_to_void_parameter, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
Future<void> save() async {}

void run(Stream<int> values) {
  // The zone of the application reports these failures.
  // ignore: async_callback_to_void_parameter
  values.listen((value) async => await save());
  values.listen((value) async => await save());
}
''');

      expect(violations, [reportedAt(7, 17, '(value) async')]);
    });
  });
}
