import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group("assay's rule registry", () {
    test('lists the five rules of the first milestone and nothing else', () {
      expect(ruleRegistry.rules.map((rule) => rule.name), [
        'avoid_dynamic',
        'avoid_non_null_assertion',
        'avoid_swallowed_errors',
        'no_placeholder_implementation',
        'suppression_requires_justification',
      ]);
    });

    test('lists blocking rules only, so far', () {
      expect(
        ruleRegistry.rules.map((rule) => rule.tier),
        everyElement(Tier.blocking),
      );
    });

    test('finds a rule by its name', () {
      final rule = ruleRegistry.find('avoid_non_null_assertion');

      expect(rule, isA<AvoidNonNullAssertion>());
    });

    test('finds nothing for an unknown name', () {
      expect(ruleRegistry.find('no_such_rule'), isNull);
      expect(ruleRegistry.find(''), isNull);
      expect(ruleRegistry.find('AVOID_NON_NULL_ASSERTION'), isNull);
    });

    test('builds every documentation address from the rule name and the one '
        'base address', () {
      for (final rule in ruleRegistry.rules) {
        expect(
          rule.documentationAddress.toString(),
          'https://assay.invalid/rules/${rule.name}',
        );
      }
    });
  });

  group('a rule registry', () {
    test('lists its rules in the order given', () {
      final registry = RuleRegistry(const [_Named('second'), _Named('first')]);

      expect(registry.rules.map((rule) => rule.name), ['second', 'first']);
      expect(registry.find('first')?.name, 'first');
    });

    test('refuses two rules of one name', () {
      expect(
        () => RuleRegistry(const [_Named('twice'), _Named('twice')]),
        throwsArgumentError,
      );
    });
  });

  test('the documentation address of a rule is the base address followed by '
      'its name', () {
    expect(
      ruleDocumentationAddress('some_rule').toString(),
      'https://assay.invalid/rules/some_rule',
    );
    expect(
      const _Named('some_rule').documentationAddress.toString(),
      'https://assay.invalid/rules/some_rule',
    );
  });
}

final class _Named extends Rule {
  const _Named(this.name);

  @override
  final String name;

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'A test message.';

  @override
  String get howToFix => 'A test how-to-fix text.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      const [];
}
