import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidSwallowedErrors();

  /// A violation that covers the head of a catch clause on [line]: from
  /// [startColumn] up to, and not including, [endColumn].
  Matcher reportedAt(int line, int startColumn, int endColumn) => isViolationOf(
    'avoid_swallowed_errors',
    ViolationRange(
      startLine: line,
      startColumn: startColumn,
      endLine: line,
      endColumn: endColumn,
    ),
  );

  group('avoid_swallowed_errors declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'avoid_swallowed_errors');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('no rule parameters beyond the common two', () {
      expect(rule.parameterSchema.own, isEmpty);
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
        'avoid_swallowed_errors',
      );
    });
  });

  group('avoid_swallowed_errors reports', () {
    test('an empty catch clause at its head, with the message and the '
        'how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task) {
  try {
    task();
  } catch (error) {}
}
''');

      expect(violations, [reportedAt(4, 5, 18)]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a catch clause whose body holds only comments, also when its '
        'error is named _', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task) {
  try {
    task();
  } catch (_) {
    // Nothing to do about it.
  }
}
''');

      expect(violations, [reportedAt(4, 5, 14)]);
    });

    test('an empty or comments-only clause that names the type of '
        'its error', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task) {
  try {
    task();
  } on FormatException {
    // Expected for old files.
  } on UnsupportedError catch (error, stackTrace) {
  } on Exception catch (_) {
    /* Ignored. */
  }
}
''');

      expect(violations, [
        reportedAt(4, 5, 23),
        reportedAt(6, 5, 50),
        reportedAt(7, 5, 27),
      ]);
    });

    test('a clause whose body holds only empty statements and empty '
        'blocks', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task) {
  try {
    task();
  } on FormatException {
    ;
  } on UnsupportedError {
    {}
  }
}
''');

      expect(violations, [reportedAt(4, 5, 23), reportedAt(6, 5, 24)]);
    });

    test('a clause for every error that leaves without using it: it returns, '
        'prints a fixed text, throws another error or sets a flag', () async {
      final violations = await violationsOf(rule, '''
int? parse(String text) {
  try {
    return int.parse(text);
  } catch (error) {
    return null;
  }
}

void save(void Function() write) {
  try {
    write();
  } catch (error, stackTrace) {
    print('Saving failed.');
  }
}

void load(void Function() read) {
  try {
    read();
  } catch (_) {
    throw UnsupportedError('Loading failed.');
  }
}

bool failed = false;

void send(void Function() post) {
  try {
    post();
  } catch (error) {
    failed = true;
  }
}
''');

      expect(violations, [
        reportedAt(4, 5, 18),
        reportedAt(12, 5, 30),
        reportedAt(20, 5, 14),
        reportedAt(30, 5, 18),
      ]);
    });

    test('a clause on Exception, Error or Object that leaves '
        'without using the error', () async {
      final violations = await violationsOf(rule, '''
int? parse(String text) {
  try {
    return int.parse(text);
  } on Exception catch (error) {
    return null;
  } on Error {
    return -1;
  } on Object catch (_) {
    return -2;
  }
}
''');

      expect(violations, [
        reportedAt(4, 5, 31),
        reportedAt(6, 5, 13),
        reportedAt(8, 5, 24),
      ]);
    });

    test('a clause whose only rethrow belongs to a catch clause '
        'inside it', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task, void Function() cleanUp) {
  try {
    task();
  } catch (outer) {
    try {
      cleanUp();
    } catch (inner) {
      rethrow;
    }
  }
}
''');

      expect(violations, [reportedAt(4, 5, 18)]);
    });

    test('a clause that uses another variable with the name of an '
        'error', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task, Object error) {
  try {
    task();
  } catch (_) {
    print(error);
  }
}
''');

      expect(violations, [reportedAt(4, 5, 14)]);
    });
  });

  group('avoid_swallowed_errors does not report', () {
    test('a clause that rethrows', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task, void Function() cleanUp) {
  try {
    task();
  } on FormatException {
    rethrow;
  } catch (error) {
    cleanUp();
    rethrow;
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a clause that passes the error to a logging or reporting '
        'call', () async {
      final violations = await violationsOf(rule, r'''
void log(String message, [Object? error, StackTrace? stackTrace]) {}

void run(void Function() task) {
  try {
    task();
  } on UnsupportedError catch (error) {
    print('The task failed: $error');
  } catch (error, stackTrace) {
    log('The task failed.', error, stackTrace);
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a clause that uses the error in the value it returns or '
        'throws', () async {
      final violations = await violationsOf(rule, r'''
class Failure {
  Failure(this.cause);

  final Object cause;
}

Object? parse(String text) {
  try {
    return int.parse(text);
  } on FormatException catch (error) {
    return Failure(error);
  } catch (error) {
    throw UnsupportedError('Not a number: $error');
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a clause that assigns the error, also inside a closure', () async {
      final violations = await violationsOf(rule, '''
Object? lastError;

void run(void Function() task, void Function(void Function()) later) {
  try {
    task();
  } on UnsupportedError catch (error) {
    lastError = error;
  } catch (error) {
    later(() => lastError = error);
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a clause that tests the error to decide what to do', () async {
      final violations = await violationsOf(rule, '''
int? parse(String text) {
  try {
    return int.parse(text);
  } catch (error) {
    if (error is FormatException) return null;
    return -1;
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a clause that uses only the stack trace', () async {
      final violations = await violationsOf(rule, '''
void report(StackTrace stackTrace) {}

void run(void Function() task) {
  try {
    task();
  } catch (_, stackTrace) {
    report(stackTrace);
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a clause on one specific type of error that handles it '
        'without using it', () async {
      final violations = await violationsOf(rule, '''
int? parse(String text) {
  try {
    return int.parse(text);
  } on FormatException {
    return null;
  } on UnsupportedError catch (_) {
    return -1;
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a clause that uses its error inside a catch clause within '
        'it', () async {
      final violations = await violationsOf(rule, '''
void report(Object error) {}

void run(void Function() task, void Function() cleanUp) {
  try {
    task();
  } catch (outer) {
    try {
      cleanUp();
    } catch (inner) {
      report(outer);
      report(inner);
    }
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a finally block, or an error callback of a future or a '
        'stream', () async {
      final violations = await violationsOf(rule, '''
void run(void Function() task, void Function() cleanUp) {
  try {
    task();
  } finally {
    cleanUp();
  }
}

Future<void> wait(Future<void> pending, Stream<int> numbers) async {
  await pending.catchError((Object _) {});
  await pending.then((_) {}, onError: (Object _) {});
  numbers.listen((_) {}, onError: (Object _) {});
}
''');

      expect(violations, isEmpty);
    });
  });
}
