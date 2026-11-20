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
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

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
/// The adapter cannot see the other diagnostics of a compilation unit, so it
/// also reports in a file that does not compile. assay's engine does not judge
/// such a file; here the two hosts differ.
final class RuleAdapter extends AnalysisRule {
  /// Creates the adapter of [rule].
  ///
  /// [parameters] is where the adapter learns whether [rule] judges a file
  /// and under which rule parameters.
  RuleAdapter(
    this.rule, {
    RuleParameterProvider parameters = const DefaultRuleParameters(),
  }) : _parameters = parameters,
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

  final RuleParameterProvider _parameters;

  @override
  final LintCode diagnosticCode;

  @override
  void registerNodeProcessors(
    RuleVisitorRegistry registry,
    RuleContext context,
  ) {
    registry.addCompilationUnit(this, _UnitVisitor(this, context));
  }

  /// Reports the violations of [rule] in [unit], unless the provider says
  /// that the rule does not judge it.
  void _judge(ResolvedUnit unit) {
    final parameters = _parameters.parametersFor(rule, unit);
    // A provider that hands on rule parameters which say the rule is off is
    // honoured as well: only `false` has an effect.
    if (parameters == null || !parameters.enabled) return;
    for (final violation in rule.violationsIn(unit, parameters)) {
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
