import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `json_cast_to_typed_collection`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = JsonCastToTypedCollection();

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

  group('json_cast_to_typed_collection in the analyzer host', () {
    test(
      'an index into the parameter of a fromJson cast to a list of '
      'strings, with the message and the how-to-fix text of the rule',
      () async {
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(
            '''
class Post {
  Post(this.tags);

  factory Post.fromJson(Map<String, dynamic> json) =>
      Post(json['tags'] as List<String>);

  final List<String> tags;
}
''',
            [at(5, 12, "json['tags'] as List<String>")],
          );

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for a cast to a list of dynamic, or of a map that is '
        'not decoded', () async {
      await expectViolations('''
class Post {
  Post(this.tags);

  factory Post.fromJson(Map<String, dynamic> json) =>
      Post(json['tags'] as List<dynamic>);

  factory Post.of(Map<String, dynamic> values) =>
      Post(values['tags'] as List<String>);

  final List<Object?> tags;
}
''', []);
    });
  });
}
