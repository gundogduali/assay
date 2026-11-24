import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/documentation.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:meta/meta.dart';

/// A named check that examines Dart source against one coding constraint.
///
/// A rule is written once against this interface and runs in both hosts.
/// Given a resolved compilation unit and its rule parameters, it returns its
/// violations; it walks the syntax tree itself.
///
/// A rule extends this class and never implements it, so that an optional
/// member, such as its [fix], is added here without touching the rules that
/// have none.
abstract base class Rule {
  /// Creates a rule. A rule holds no state and takes no arguments: everything
  /// it declares, its [tier] included, is fixed in the rule.
  const Rule();

  /// The name of the rule, in lower case with underscores.
  String get name;

  /// The tier of the rule. It is fixed here and nothing can change it.
  Tier get tier;

  /// The kind of code the rule applies to.
  RuleScope get scope;

  /// The first of the three presets that switches the rule on; each preset
  /// after it switches it on as well.
  ///
  /// It is the first preset that holds a rule of the rule's [tier], unless
  /// the rule says otherwise: a blocking rule whose false-positive rate is
  /// not yet measured waits in `recommended`, and an advisory rule on a
  /// matter of reading rather than of defects waits in `strict`.
  Preset get lowestPreset => Preset.firstContaining(tier);

  /// What is wrong at a violation of the rule.
  String get message;

  /// One line that says how to fix a violation of the rule.
  String get howToFix;

  /// The schema of the rule's parameters. Every schema holds the two common
  /// rule parameters; a rule overrides this to add its own.
  RuleParameterSchema get parameterSchema => const RuleParameterSchema();

  /// The address of the rule's documentation page, built from its [name].
  @nonVirtual
  Uri get documentationAddress => ruleDocumentationAddress(name);

  /// The violations of the rule in the resolved compilation unit [unit],
  /// under the rule parameters [parameters].
  ///
  /// The two common rule parameters are applied by the hosts, not here.
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters);

  /// The fix of the rule, or `null` for a rule that has none.
  ///
  /// A rule that has a fix overrides this, and that is all it does for it:
  /// the editor offers the fix at each violation of the rule through the
  /// plugin's one wrapper for fixes, `assay fix` applies it, and a violation
  /// of the rule says in a result that a fix is available, unless the fix
  /// says it is not available for that violation.
  RuleFix? get fix => null;

  /// A violation of this rule that covers [entity], a node or a token of
  /// [unit].
  @protected
  Violation violationAt(ResolvedUnit unit, SyntacticEntity entity) =>
      violationBetween(unit, entity, entity);

  /// A violation of this rule that covers the source from the start of
  /// [first] to the end of [last], two nodes or tokens of [unit].
  @protected
  Violation violationBetween(
    ResolvedUnit unit,
    SyntacticEntity first,
    SyntacticEntity last,
  ) {
    final start = unit.lineInfo.getLocation(first.offset);
    final end = unit.lineInfo.getLocation(last.end);
    return Violation(
      rule: name,
      file: unit.path,
      range: ViolationRange(
        startLine: start.lineNumber,
        startColumn: start.columnNumber,
        endLine: end.lineNumber,
        endColumn: end.columnNumber,
      ),
      message: message,
      howToFix: howToFix,
    );
  }
}
