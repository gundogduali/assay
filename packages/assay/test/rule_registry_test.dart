import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group("assay's rule registry", () {
    test('lists the 24 rules of assay, each with its tier and the kind of '
        'code it applies to', () {
      expect(
        [
          for (final rule in ruleRegistry.rules)
            (rule.name, rule.tier, rule.scope),
        ],
        const [
          ('avoid_dynamic', Tier.blocking, RuleScope.dart),
          ('avoid_non_null_assertion', Tier.blocking, RuleScope.dart),
          ('avoid_swallowed_errors', Tier.blocking, RuleScope.dart),
          ('no_placeholder_implementation', Tier.blocking, RuleScope.dart),
          ('suppression_requires_justification', Tier.blocking, RuleScope.dart),
          ('no_equal_branches', Tier.blocking, RuleScope.dart),
          ('test_requires_assertion', Tier.blocking, RuleScope.dart),
          ('no_trivial_assertion', Tier.blocking, RuleScope.dart),
          ('avoid_late', Tier.advisory, RuleScope.dart),
          ('no_commented_out_code', Tier.advisory, RuleScope.dart),
          ('avoid_unused_parameters', Tier.advisory, RuleScope.dart),
          ('no_magic_number', Tier.advisory, RuleScope.dart),
          ('avoid_global_mutable_state', Tier.advisory, RuleScope.dart),
          ('max_function_length', Tier.advisory, RuleScope.dart),
          ('max_cyclomatic_complexity', Tier.advisory, RuleScope.dart),
          ('max_nesting_depth', Tier.advisory, RuleScope.dart),
          ('max_parameters', Tier.advisory, RuleScope.dart),
          ('max_file_length', Tier.advisory, RuleScope.dart),
          ('setstate_after_await', Tier.blocking, RuleScope.flutter),
          ('dispose_owned_resources', Tier.blocking, RuleScope.flutter),
          ('no_side_effects_in_build', Tier.blocking, RuleScope.flutter),
          ('avoid_widget_returning_methods', Tier.advisory, RuleScope.flutter),
          ('max_widget_nesting', Tier.advisory, RuleScope.flutter),
          (
            'avoid_shrink_wrap_in_scrollables',
            Tier.advisory,
            RuleScope.flutter,
          ),
        ],
      );
    });

    test('holds 18 rules for any Dart code and 6 for code that uses Flutter, '
        '11 of them blocking and 13 advisory', () {
      int count(bool Function(Rule rule) test) =>
          ruleRegistry.rules.where(test).length;

      expect(ruleRegistry.rules, hasLength(24));
      expect(count((rule) => rule.scope == RuleScope.dart), 18);
      expect(count((rule) => rule.scope == RuleScope.flutter), 6);
      expect(count((rule) => rule.tier == Tier.blocking), 11);
      expect(count((rule) => rule.tier == Tier.advisory), 13);
    });

    test('gives a limit rule no limit of its own: each of the six has the '
        'rule parameter max, which is no limit until a preset or the project '
        'gives one', () {
      final limitRules = {
        for (final rule in ruleRegistry.rules)
          for (final parameter in rule.parameterSchema.own)
            if (parameter is LimitRuleParameter) rule.name: parameter,
      };

      expect(limitRules.keys, [
        'max_function_length',
        'max_cyclomatic_complexity',
        'max_nesting_depth',
        'max_parameters',
        'max_file_length',
        'max_widget_nesting',
      ]);
      for (final parameter in limitRules.values) {
        expect(parameter.name, 'max');
        expect(parameter.defaultValue, const Limit.none());
      }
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
