import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/documentation.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/sdk_diagnostic.dart';
import 'package:assay/src/rule_core/security_class.dart';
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

  /// The names of the rules whose violations this rule takes over, so that
  /// one defect at one place is one violation: a rule that reports a defect
  /// more precisely than a broader rule, at a place where that rule reports
  /// as well, takes that rule's violation over.
  ///
  /// Where this rule judges a file, a violation of one of these rules there
  /// is not reported when a violation of this rule takes it over: its range
  /// is the place the violation of this rule takes over, its
  /// [Violation.takesOverAt]. Where this rule does not judge the file,
  /// because the rule map in effect does not switch it on, `enabled: false`
  /// switches it off or its own `exclude` covers the file, the other rule
  /// reports there as it always does. Both hosts apply this before any
  /// suppression: a suppression of the violation of this rule hides the
  /// defect at that place, and the violation taken over stays taken over.
  Set<String> get takesOver => const {};

  /// Whether [own], a violation of this rule, takes over [other], a
  /// violation of another rule in the same file, by [takesOver].
  @nonVirtual
  bool takesOverViolation(Violation own, Violation other) =>
      takesOver.contains(other.rule) &&
      own.file == other.file &&
      own.takesOverAt == other.range;

  /// The diagnostic of the Dart SDK that reports the defect of this rule
  /// as well, from one release of the SDK on, or `null` for a rule whose
  /// defect the SDK does not report: one defect at one place is one
  /// violation, so where the standard analysis reports it, this rule
  /// leaves the place to it.
  ///
  /// A violation of this rule is not reported where the SDK that runs the
  /// standard analysis is that release or a later one and the configuration
  /// in effect has the diagnostic on, by [SdkDiagnostic.isReportedUnder],
  /// unless the violation is of a form the diagnostic leaves out, by its
  /// [Violation.isOutsideSdkDiagnostic]. On an earlier SDK, and where the
  /// configuration has the diagnostic off, this rule reports as it always
  /// did. Both hosts apply this once the rules that take over the
  /// violations of others have taken them, and before any suppression: a
  /// suppression of the SDK's diagnostic hides the defect at its place.
  SdkDiagnostic? get reportedBySdk => null;

  /// The security class of this rule, or `null` for a rule whose defect is
  /// no security weakness: what a rule of security reports in the terms of
  /// the standard lists of security, its weaknesses of the common weakness
  /// list, its risk of the mobile list of 2024 and its severity. It is
  /// fixed in the rule, as its [tier] is.
  ///
  /// It changes nothing of what the rule reports or where, in either host:
  /// the SARIF reporter writes it into the rule's descriptor, where code
  /// scanning reads it to list the rule's violations as security alerts and
  /// to rank them by its severity.
  SecurityClass? get security => null;

  /// A violation of this rule that covers [entity], a node or a token of
  /// [unit]; [isOutsideSdkDiagnostic] says that it is of a form that
  /// [reportedBySdk] leaves out.
  @protected
  Violation violationAt(
    ResolvedUnit unit,
    SyntacticEntity entity, {
    bool isOutsideSdkDiagnostic = false,
  }) => violationBetween(
    unit,
    entity,
    entity,
    isOutsideSdkDiagnostic: isOutsideSdkDiagnostic,
  );

  /// A violation of this rule that covers the source from the start of
  /// [first] to the end of [last], two nodes or tokens of [unit];
  /// [isOutsideSdkDiagnostic] says that it is of a form that
  /// [reportedBySdk] leaves out.
  @protected
  Violation violationBetween(
    ResolvedUnit unit,
    SyntacticEntity first,
    SyntacticEntity last, {
    bool isOutsideSdkDiagnostic = false,
  }) {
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
      isOutsideSdkDiagnostic: isOutsideSdkDiagnostic,
    );
  }
}
