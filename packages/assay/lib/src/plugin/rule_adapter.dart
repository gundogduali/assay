import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay/src/plugin/rule_parameter_provider.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/suppression/suppression.dart';
import 'package:assay/src/suppression/suppression_scanner.dart';

/// A rule that threw while it judged one file in the analyzer host, or
/// whose fix threw while it was written there: the rule, the path of the
/// file, and what was thrown.
typedef RuleFailure = ({
  Rule rule,
  String path,
  Object error,
  StackTrace stackTrace,
});

/// The plugin adapter: presents one rule as the analyzer's native rule type,
/// so that the analyzer host runs it.
///
/// It is generic. A rule needs no code of its own for the analyzer host, and
/// this library is the only place in assay that touches the analyzer's native
/// rule-registration API, which is being replaced.
///
/// The adapter registers once per compilation unit, lets the rule walk the
/// syntax tree itself and reports each violation through the analyzer's
/// reporting call. A blocking rule reports at warning severity and an advisory
/// rule at info severity; the how-to-fix text of a violation is the correction
/// text of its diagnostic.
///
/// The analysis server applies a suppression to a plugin's diagnostic only
/// where it names the rule with the plugin's name, as
/// `assay/avoid_dynamic`, or is a blanket form. A suppression that names the
/// rule by its name alone, the way a suppression names an SDK lint, is
/// applied by the adapter itself: it does not report a violation that a
/// suppression names in either form, by the line rules of the analyzer. A
/// suppression of `suppression_requires_justification` silences it here in
/// both forms, as the analysis server lets the prefixed one.
///
/// The adapter cannot see the other diagnostics of a compilation unit, so it
/// also reports in a file that does not compile. assay's engine does not judge
/// such a file; here the two hosts differ.
///
/// A rule that takes over the violations of the adapter's rule, by its
/// `takesOver`, is run here as well where it judges the file, since the
/// analyzer tells no rule what another one found: a violation it takes over
/// is not reported, so that the place carries one violation, as in assay's
/// engine. Whether it judges the file is the provider's to say, the rule map
/// included, which the analyzer otherwise applies itself.
///
/// A rule that names a diagnostic of the SDK by its `reportedBySdk` leaves
/// its violations to that diagnostic where the provider says the analysis
/// reports it, but those of a form the diagnostic leaves out: the analysis
/// server that runs the plugin reports the place itself, as the standard
/// analysis does beside assay's engine.
///
/// They differ on a rule that fails as well. Whatever a rule throws for one
/// file ends here: the rule reports nothing in that file, every other rule
/// reports there as usual, and nothing reaches the analysis server, which
/// would drop every diagnostic of the file with it. assay's engine reports
/// such a file as not judged; the analyzer host has no way to say so, and
/// the failure goes to whoever the adapter was told to tell.
final class RuleAdapter extends AnalysisRule {
  /// Creates the adapter of [rule].
  ///
  /// [parameters] is where the adapter learns whether [rule] judges a file
  /// and under which rule parameters. [onFailure] is told of every file in
  /// which [rule] threw; nobody is unless it is given. [takenOverBy] are the
  /// rules that take over the violations of [rule]; none unless given.
  RuleAdapter(
    this.rule, {
    RuleParameterProvider parameters = const DefaultRuleParameters(),
    void Function(RuleFailure failure) onFailure = _tellNobody,
    Iterable<Rule> takenOverBy = const [],
  }) : _parameters = parameters,
       _onFailure = onFailure,
       takenOverBy = List.unmodifiable(takenOverBy),
       diagnosticCode = LintCode(
         rule.name,
         _messagePlaceholder,
         correctionMessage: _howToFixPlaceholder,
         severity: switch (rule.tier) {
           Tier.blocking => DiagnosticSeverity.WARNING,
           Tier.advisory => DiagnosticSeverity.INFO,
         },
       ),
       super(name: rule.name, description: rule.message);

  /// Each diagnostic takes its texts from its violation, so the code holds
  /// only the places for them.
  static const _messagePlaceholder = '{0}';
  static const _howToFixPlaceholder = '{1}';

  /// The rule this adapter presents.
  final Rule rule;

  /// The rules that take over the violations of [rule], by their
  /// `takesOver`.
  final List<Rule> takenOverBy;

  final RuleParameterProvider _parameters;

  final void Function(RuleFailure failure) _onFailure;

  @override
  final LintCode diagnosticCode;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addCompilationUnit(this, _UnitVisitor(this, context));
  }

  /// The rule parameters under which [rule] judges [unit], or `null` where
  /// the provider says that it does not judge it. A provider that hands on
  /// rule parameters which say the rule is off is honoured as well: only
  /// `false` has an effect.
  RuleParameters? parametersFor(ResolvedUnit unit) =>
      _judgingParametersOf(rule, unit);

  /// The rule parameters under which [judging] judges [unit], or `null`
  /// where the provider says that it does not.
  RuleParameters? _judgingParametersOf(Rule judging, ResolvedUnit unit) {
    final parameters = _parameters.parametersFor(judging, unit);
    return parameters == null || !parameters.enabled ? null : parameters;
  }

  /// Reports the violations of [rule] in [unit], unless the provider says
  /// that the rule does not judge it.
  void _judge(ResolvedUnit unit) {
    final parameters = parametersFor(unit);
    if (parameters == null) return;
    final violations = _withoutLeftToSdk(
      unit,
      _withoutTakenOver(unit, _violationsOf(rule, unit, parameters)),
    );
    // A file is read for its suppressions only where the rule found
    // something they could hide.
    final suppressions = violations.isEmpty
        ? const <Suppression>[]
        : suppressionsOf(unit);
    for (final violation in violations) {
      if (_isSilenced(violation, suppressions)) continue;
      final start = _offsetOf(
        unit.lineInfo,
        violation.range.startLine,
        violation.range.startColumn,
      );
      final end = _offsetOf(
        unit.lineInfo,
        violation.range.endLine,
        violation.range.endColumn,
      );
      reportAtOffset(
        start,
        end - start,
        arguments: [violation.message, violation.howToFix],
      );
    }
  }

  /// Whether one of [suppressions], the suppressions of the file [violation]
  /// is in, names [rule] in either form and covers the line [violation]
  /// starts on.
  bool _isSilenced(Violation violation, List<Suppression> suppressions) =>
      suppressions.any(
        (suppression) => suppression.silencesRule(
          rule.name,
          line: violation.range.startLine,
        ),
      );

  /// [violations], the violations of [rule] in [unit], without each that a
  /// violation of a rule which takes over [rule] and judges [unit] takes
  /// over.
  List<Violation> _withoutTakenOver(
    ResolvedUnit unit,
    List<Violation> violations,
  ) {
    if (violations.isEmpty) return violations;
    final taking = [
      for (final taker in takenOverBy)
        if (_parameters.switchesOn(taker, unit))
          if (_judgingParametersOf(taker, unit) case final parameters?)
            for (final violation in _violationsOf(taker, unit, parameters))
              (rule: taker, violation: violation),
    ];
    return [
      for (final violation in violations)
        if (!taking.any(
          (taker) => taker.rule.takesOverViolation(taker.violation, violation),
        ))
          violation,
    ];
  }

  /// [violations], the violations of [rule] in [unit], without each that it
  /// leaves to the diagnostic of the SDK it names, where the analysis
  /// reports that diagnostic.
  List<Violation> _withoutLeftToSdk(
    ResolvedUnit unit,
    List<Violation> violations,
  ) {
    final diagnostic = rule.reportedBySdk;
    if (violations.isEmpty ||
        diagnostic == null ||
        !_parameters.reportsSdkDiagnostic(diagnostic, unit)) {
      return violations;
    }
    return [
      for (final violation in violations)
        if (violation.isOutsideSdkDiagnostic) violation,
    ];
  }

  /// The violations of [judging], [rule] or a rule that takes it over, in
  /// [unit] under [parameters], or none when the rule throws: an exception,
  /// or an error such as a stack overflow on source it was not written for.
  List<Violation> _violationsOf(
    Rule judging,
    ResolvedUnit unit,
    RuleParameters parameters,
  ) {
    try {
      return judging.violationsIn(unit, parameters);
    } on Object catch (error, stackTrace) {
      _onFailure((
        rule: judging,
        path: unit.path,
        error: error,
        stackTrace: stackTrace,
      ));
      return const [];
    }
  }

  static void _tellNobody(RuleFailure failure) {}

  /// The offset of the one-based [line] and [column] of a [ViolationRange].
  static int _offsetOf(LineInfo lineInfo, int line, int column) =>
      lineInfo.getOffsetOfLine(line - 1) + column - 1;
}

/// Hands each compilation unit the analyzer visits to the adapter's rule.
final class _UnitVisitor extends SimpleAstVisitor<void> {
  _UnitVisitor(this._adapter, this._context);

  final RuleAdapter _adapter;
  final RuleContext _context;

  @override
  void visitCompilationUnit(CompilationUnit node) {
    final current = _context.currentUnit;
    final library = _context.libraryElement;
    if (current == null || library == null) return;
    _adapter._judge(
      ResolvedUnit(
        path: current.file.path,
        content: current.content,
        lineInfo: node.lineInfo,
        unit: node,
        libraryElement: library,
        typeProvider: _context.typeProvider,
        typeSystem: _context.typeSystem,
      ),
    );
  }
}
