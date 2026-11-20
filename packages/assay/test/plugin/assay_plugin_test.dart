import 'package:analysis_server_plugin/registry.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:assay/assay.dart';
import 'package:assay/main.dart' as entry_point;
import 'package:assay/src/plugin/assay_plugin.dart';
import 'package:assay/src/plugin/rule_adapter.dart';
import 'package:test/test.dart';

void main() {
  group('the plugin entry point', () {
    test('is the plugin named assay', () {
      expect(entry_point.plugin.name, 'assay');
    });

    test('registers every rule of the rule registry, through the plugin '
        'adapter', () {
      final registered = _RecordingRegistry();

      entry_point.plugin.register(registered);

      expect(
        registered.switchedOnByOptions.map((rule) => rule.name),
        ruleRegistry.rules.map((rule) => rule.name),
      );
      expect(registered.switchedOnByOptions, everyElement(isA<RuleAdapter>()));
    });

    test('registers no rule that is on without an options file saying '
        'so', () {
      final registered = _RecordingRegistry();

      entry_point.plugin.register(registered);

      expect(registered.alwaysOn, isEmpty);
    });
  });

  group('the plugin', () {
    test('registers whatever rules its registry lists, in their order, so a '
        'later rule needs no change to it', () {
      final registered = _RecordingRegistry();
      final plugin = AssayPlugin(
        rules: RuleRegistry(const [
          _Named('second', Tier.advisory),
          _Named('first', Tier.blocking),
        ]),
      );

      plugin.register(registered);

      expect(registered.switchedOnByOptions.map((rule) => rule.name), [
        'second',
        'first',
      ]);
    });
  });
}

/// Records what a plugin registers. Only the two calls that register a rule
/// are answered.
final class _RecordingRegistry implements PluginRegistry {
  /// The rules registered to be on only where an options file switches them
  /// on.
  final List<AbstractAnalysisRule> switchedOnByOptions = [];

  /// The rules registered to be on everywhere.
  final List<AbstractAnalysisRule> alwaysOn = [];

  @override
  void registerLintRule(AbstractAnalysisRule rule) =>
      switchedOnByOptions.add(rule);

  @override
  void registerWarningRule(AbstractAnalysisRule rule) => alwaysOn.add(rule);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Named extends Rule {
  const _Named(this.name, this.tier);

  @override
  final String name;

  @override
  final Tier tier;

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
