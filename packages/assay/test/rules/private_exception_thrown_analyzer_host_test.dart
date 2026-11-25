import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `private_exception_thrown`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = PrivateExceptionThrown();

  const source = '''
class _QuotaExceeded implements Exception {}

void upload(int size) {
  if (size > 10) throw _QuotaExceeded();
}
''';

  group('private_exception_thrown in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '_QuotaExceeded', inside: 'class _QuotaExceeded'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class _Stopped implements Exception {}

int run(int step) {
  try {
    if (step < 0) throw _Stopped();
  } on _Stopped {
    return 1;
  }
  return 0;
}
''', []),
      );
    });
  });
}
