import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `json_number_cast_to_double`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = JsonNumberCastToDouble();

  const source = '''
class Price {
  Price(this.amount);

  factory Price.fromJson(Map<String, dynamic> json) =>
      Price(json['amount'] as double);

  final double amount;
}
''';

  group('json_number_cast_to_double in the analyzer host', () {
    test('an index into the parameter of a fromJson cast to double, with the '
        'message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, "json['amount'] as double"),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test(
      'nothing for a cast to num, or of a map that is not decoded',
      () async {
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations('''
class Price {
  Price(this.amount);

  factory Price.fromJson(Map<String, dynamic> json) =>
      Price((json['amount'] as num).toDouble());

  factory Price.of(Map<String, dynamic> values) =>
      Price(values['amount'] as double);

  final double amount;
}
''', []),
        );
      },
    );

    test('the fix casts to num and converts', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(
        fixed,
        source.replaceFirst(
          "json['amount'] as double",
          "(json['amount'] as num).toDouble()",
        ),
      );
    });
  });
}
