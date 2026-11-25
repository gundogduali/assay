import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `duplicate_enum_constant`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = DuplicateEnumConstant();

  const source = '''
enum Endpoint {
  users('/users'),
  posts('/users'),
  tags('/tags');

  const Endpoint(this.path);

  final String path;
}
''';

  group('duplicate_enum_constant in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [rangeOfText(source, 'posts')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
enum Indent {
  none(0),
  block(2),
  cascade(2),
  expression(4),
  infix(4);

  const Indent(this.spaces);

  final int spaces;
}
''', []),
      );
    });
  });
}
