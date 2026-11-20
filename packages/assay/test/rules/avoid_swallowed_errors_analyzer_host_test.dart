import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `avoid_swallowed_errors`. They state the same
/// places as the own-harness tests in `avoid_swallowed_errors_test.dart`; the
/// two files are kept in step.
void main() {
  const rule = AvoidSwallowedErrors();

  /// The range of the head of a catch clause on [line]: from [startColumn] up
  /// to, and not including, [endColumn].
  ViolationRange at(int line, int startColumn, int endColumn) => ViolationRange(
    startLine: line,
    startColumn: startColumn,
    endLine: line,
    endColumn: endColumn,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  group('avoid_swallowed_errors reports in the analyzer host', () {
    test('an empty catch clause at its head, with the message and the '
        'how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void run(void Function() task) {
  try {
    task();
  } catch (error) {}
}
''',
          [at(4, 5, 18)],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a catch clause whose body holds only comments, also when its '
        'error is named _', () async {
      await expectViolations(
        '''
void run(void Function() task) {
  try {
    task();
  } catch (_) {
    // Nothing to do about it.
  }
}
''',
        [at(4, 5, 14)],
      );
    });

    test('an empty or comments-only clause that names the type of '
        'its error', () async {
      await expectViolations(
        '''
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
''',
        [at(4, 5, 23), at(6, 5, 50), at(7, 5, 27)],
      );
    });

    test('a clause whose body holds only empty statements and empty '
        'blocks', () async {
      await expectViolations(
        '''
void run(void Function() task) {
  try {
    task();
  } on FormatException {
    ;
  } on UnsupportedError {
    {}
  }
}
''',
        [at(4, 5, 23), at(6, 5, 24)],
      );
    });

    test('a clause for every error that leaves without using it: it returns, '
        'prints a fixed text, throws another error or sets a flag', () async {
      await expectViolations(
        '''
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
''',
        [at(4, 5, 18), at(12, 5, 30), at(20, 5, 14), at(30, 5, 18)],
      );
    });

    test('a clause on Exception, Error or Object that leaves '
        'without using the error', () async {
      await expectViolations(
        '''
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
''',
        [at(4, 5, 31), at(6, 5, 13), at(8, 5, 24)],
      );
    });

    test('a clause whose only rethrow belongs to a catch clause '
        'inside it', () async {
      await expectViolations(
        '''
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
''',
        [at(4, 5, 18)],
      );
    });

    test('a clause that uses another variable with the name of an '
        'error', () async {
      await expectViolations(
        '''
void run(void Function() task, Object error) {
  try {
    task();
  } catch (_) {
    print(error);
  }
}
''',
        [at(4, 5, 14)],
      );
    });
  });

  group('avoid_swallowed_errors does not report in the analyzer host', () {
    test('a clause that rethrows', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a clause that passes the error to a logging or reporting '
        'call', () async {
      await expectViolations(r'''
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
''', const []);
    });

    test('a clause that uses the error in the value it returns or '
        'throws', () async {
      await expectViolations(r'''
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
''', const []);
    });

    test('a clause that assigns the error, also inside a closure', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a clause that tests the error to decide what to do', () async {
      await expectViolations('''
int? parse(String text) {
  try {
    return int.parse(text);
  } catch (error) {
    if (error is FormatException) return null;
    return -1;
  }
}
''', const []);
    });

    test('a clause that uses only the stack trace', () async {
      await expectViolations('''
void report(StackTrace stackTrace) {}

void run(void Function() task) {
  try {
    task();
  } catch (_, stackTrace) {
    report(stackTrace);
  }
}
''', const []);
    });

    test('a clause on one specific type of error that handles it '
        'without using it', () async {
      await expectViolations('''
int? parse(String text) {
  try {
    return int.parse(text);
  } on FormatException {
    return null;
  } on UnsupportedError catch (_) {
    return -1;
  }
}
''', const []);
    });

    test('a clause that uses its error inside a catch clause within '
        'it', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a finally block, or an error callback of a future or a '
        'stream', () async {
      await expectViolations('''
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
''', const []);
    });
  });
}
