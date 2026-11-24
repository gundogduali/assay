import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `complete_error_without_stack_trace`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = CompleteErrorWithoutStackTrace();

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  /// [source] as the fix leaves it, applied at the violation that is [at]
  /// in source order, or `null` where no fix is offered there.
  Future<String?> fixed(String source, {int at = 0}) async {
    String? text;
    await inAnalyzerHost(rule, (host) async {
      text = await host.fixedAt(source, at: at);
    });
    return text;
  }

  group('complete_error_without_stack_trace in the analyzer host', () {
    test('completeError with the error alone in a catch clause, with the '
        'message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
import 'dart:async';

void run(Completer<int> done) {
  try {
    done.complete(1);
  } catch (error) {
    done.completeError(error);
  }
}
''',
          [at(7, 5, 'done.completeError(error)')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a call with the stack trace and one outside a '
        'catch clause', () async {
      await expectViolations('''
import 'dart:async';

void run(Completer<int> done) {
  try {
    done.complete(1);
  } catch (error, stackTrace) {
    done.completeError(error, stackTrace);
  }
  done.completeError(Exception('none'));
}
''', []);
    });

    test("the fix passes the clause's stack trace and names it", () async {
      expect(
        await fixed('''
import 'dart:async';

void run(Completer<int> done) {
  try {
    done.complete(1);
  } catch (error) {
    done.completeError(error);
  }
}
'''),
        '''
import 'dart:async';

void run(Completer<int> done) {
  try {
    done.complete(1);
  } catch (error, stackTrace) {
    done.completeError(error, stackTrace);
  }
}
''',
      );
    });
  });
}
