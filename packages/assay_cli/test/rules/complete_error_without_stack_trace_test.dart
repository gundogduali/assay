import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = CompleteErrorWithoutStackTrace();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'complete_error_without_stack_trace',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('complete_error_without_stack_trace declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'complete_error_without_stack_trace');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Pass the catch clause's stack trace");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('complete_error_without_stack_trace reports', () {
    test('completeError with the error alone in a catch clause, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

void run(Completer<int> done, int Function() work) {
  try {
    done.complete(work());
  } on Exception catch (error, stackTrace) {
    done.completeError(error);
  }
}
''');

      expect(violations, [reportedAt(7, 5, 'done.completeError(error)')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a clause that does not name the trace, one that catches nothing '
        'by name, a closure in the clause and another error than the '
        'caught one', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

void run(Completer<int> done, int Function() work) {
  try {
    done.complete(work());
  } on FormatException {
    done.completeError(StateError('bad'));
  } catch (error) {
    Timer.run(() => done.completeError(error));
  }
}
''');

      expect(violations, [
        reportedAt(7, 5, "done.completeError(StateError('bad'))"),
        reportedAt(9, 21, 'done.completeError(error)'),
      ]);
    });
  });

  group('complete_error_without_stack_trace does not report', () {
    test('a call with the stack trace, and a call outside a catch clause, '
        'where no trace is at hand', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

void run(Completer<int> done, int Function() work) {
  try {
    done.complete(work());
  } catch (error, stackTrace) {
    done.completeError(error, stackTrace);
  }
  if (!done.isCompleted) done.completeError(StateError('none'));
}
''');

      expect(violations, isEmpty);
    });

    test('a method named completeError of another class', () async {
      final violations = await violationsOf(rule, '''
class Job {
  void completeError(Object error) {}
}

void run(Job job, void Function() work) {
  try {
    work();
  } catch (error) {
    job.completeError(error);
  }
}
''');

      expect(violations, isEmpty);
    });
  });

  group("complete_error_without_stack_trace, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
import 'dart:async';

void run(Completer<int> first, Completer<int> second) {
  try {
    first.complete(1);
  } catch (error) {
    // The trace of this one is of no use to the caller.
    // ignore: complete_error_without_stack_trace
    first.completeError(error);
    second.completeError(error);
  }
}
''');

      expect(violations, [reportedAt(10, 5, 'second.completeError(error)')]);
    });
  });

  group("the fix of complete_error_without_stack_trace in assay's engine", () {
    test("passes the clause's stack trace, and names it stackTrace in a "
        'clause that does not name it', () async {
      expect(
        await fixedSource(rule, '''
import 'dart:async';

void run(Completer<int> done, int Function() work) {
  try {
    done.complete(work());
  } on FormatException catch (error, trace) {
    done.completeError(error);
  } catch (error) {
    done.completeError(error);
  }
}
'''),
        '''
import 'dart:async';

void run(Completer<int> done, int Function() work) {
  try {
    done.complete(work());
  } on FormatException catch (error, trace) {
    done.completeError(error, trace);
  } catch (error, stackTrace) {
    done.completeError(error, stackTrace);
  }
}
''',
      );
    });

    test('is not offered where the clause names the trace _, catches '
        'nothing by name, or already uses the name stackTrace', () async {
      const source = '''
import 'dart:async';

void run(Completer<int> done, int Function() work, Object stackTrace) {
  try {
    done.complete(work());
  } on FormatException catch (error, _) {
    done.completeError(error);
  } on StateError {
    done.completeError(StateError('bad'));
  } catch (error) {
    print(stackTrace);
    done.completeError(error);
  }
}
''';

      expect(await fixedSource(rule, source), source);
    });
  });
}
