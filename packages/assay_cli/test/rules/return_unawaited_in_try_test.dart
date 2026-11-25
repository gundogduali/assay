import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = ReturnUnawaitedInTry();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'return_unawaited_in_try',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('return_unawaited_in_try declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'return_unawaited_in_try');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Await the returned future');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test("that the analyzer's own warning unawaited_return_in_try_block "
        'reports its defect from Dart 3.13 on', () {
      expect(
        rule.reportedBySdk,
        const SdkDiagnostic.warning(
          'unawaited_return_in_try_block',
          since: SdkRelease(3, 13),
        ),
      );
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('return_unawaited_in_try reports', () {
    test('a future returned from the body of a try with a catch clause, '
        'with the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
Future<int> load() async => 1;

Future<int> run() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}
''');

      expect(violations, [reportedAt(5, 12, 'load()')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a future returned from a try with only a finally block, from a '
        'nested block or loop in the try, from a catch clause of an inner '
        'try, and a FutureOr and a nullable future', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

Future<int> load() async => 1;

Future<int> locked(Future<void> Function() release) async {
  try {
    return load();
  } finally {
    await release();
  }
}

Future<int> nested(List<int> items, FutureOr<int> Function() later) async {
  try {
    for (final item in items) {
      if (item > 0) return later();
    }
    try {
      return 1;
    } on StateError {
      return load();
    }
  } on Exception {
    return 0;
  }
}

Future<int?> maybe(Future<int?>? Function() find) async {
  try {
    return find();
  } on Exception {
    return null;
  }
}
''');

      expect(violations, [
        reportedAt(7, 12, 'load()'),
        reportedAt(16, 28, 'later()'),
        reportedAt(21, 14, 'load()'),
        reportedAt(30, 12, 'find()'),
      ]);
    });
  });

  group('return_unawaited_in_try does not report', () {
    test('an awaited future, a future returned from a catch clause or a '
        'finally block, and a value that is no future', () async {
      final violations = await violationsOf(rule, '''
Future<int> load() async => 1;

Future<int> run(int fallback) async {
  try {
    if (fallback > 0) return fallback;
    return await load();
  } on Exception {
    return load();
  }
}

Future<int> later() async {
  try {
    await load();
  } finally {
    // The finally block itself waits for nothing after it.
    // ignore: control_flow_in_finally
    return load();
  }
}
''');

      expect(violations, isEmpty);
    });

    test(
      'a return outside a try, in a function that is not async, in an '
      'async generator, in a closure inside the try, and of dynamic',
      () async {
        final violations = await violationsOf(rule, '''
Future<int> load() async => 1;

Future<int> plain() async => load();

Future<int> outside() async {
  return load();
}

Future<int> synchronous() {
  try {
    return load();
  } on Exception {
    return Future.value(0);
  }
}

Stream<int> numbers() async* {
  try {
    yield await load();
  } on Exception {
    return;
  }
}

Future<void> closures(dynamic raw) async {
  try {
    final later = () async {
      return load();
    };
    await later();
    return raw;
  } on Exception {
    return;
  }
}
''');

        expect(violations, isEmpty);
      },
    );
  });

  group('return_unawaited_in_try, beside the standard analysis of an SDK '
      'that reports unawaited_return_in_try_block,', () {
    test('leaves to that warning every future it reports: returned from a '
        'function, a getter, a method, a closure and a catch clause of an '
        'inner try, into a future of the same, a wider and no type', () async {
      const source = '''
Future<int> load() async => 1;

Future<int> run() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}

Future<int> get loaded async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}

class Store {
  Future<num> count() async {
    try {
      try {
        return 1;
      } on StateError {
        return load();
      }
    } on Exception {
      return 0;
    }
  }
}

Future<void> later() async {
  final count = () async {
    try {
      return load();
    } on Exception {
      return 0;
    }
  };
  await count();
}

dynamic untyped() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}
''';

      expect(await violationsOf(rule, source), hasLength(5));
      expect(await violationsBesideSdk(rule, source), isEmpty);
    });
  });

  group("return_unawaited_in_try, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
Future<int> load() async => 1;

Future<int> run(bool early) async {
  try {
    // The caller handles the failure of this one.
    // ignore: return_unawaited_in_try
    if (early) return load();
    return load();
  } on Exception {
    return 0;
  }
}
''');

      expect(violations, [reportedAt(8, 12, 'load()')]);
    });
  });

  group("the fix of return_unawaited_in_try in assay's engine", () {
    test('awaits the returned future, in brackets where its operators bind '
        'more loosely than await', () async {
      expect(
        await fixedSource(rule, '''
Future<int> load() async => 1;

Future<int> run(Future<int>? cached, bool fresh) async {
  try {
    if (fresh) return load();
    return cached ?? load();
  } on Exception {
    return 0;
  }
}
'''),
        '''
Future<int> load() async => 1;

Future<int> run(Future<int>? cached, bool fresh) async {
  try {
    if (fresh) return await load();
    return await (cached ?? load());
  } on Exception {
    return 0;
  }
}
''',
      );
    });
  });
}
