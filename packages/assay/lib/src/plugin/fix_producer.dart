import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analysis_server_plugin/edit/fix/fix.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/plugin/rule_adapter.dart';
import 'package:assay/src/rule_core/fix_edits.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';

/// The one wrapper by which the editor offers the fix of any rule: it
/// presents [RuleFix] as the analyzer's native fix type, at a violation of
/// the rule.
///
/// It is generic. A rule needs no code of its own for its fix to reach the
/// editor: the plugin registers this wrapper for every rule that has a fix,
/// under the code of the rule's diagnostic.
///
/// The fix is offered at one violation at a time. A fix of a plugin cannot
/// be applied across files by the analysis server; `assay fix` applies it
/// across a project.
final class FixProducer extends ResolvedCorrectionProducer {
  /// Creates the wrapper of [fix], the fix of the rule that [adapter]
  /// presents, for the diagnostic that [context] holds.
  ///
  /// The fix is written under the rule parameters that [adapter] judges the
  /// file under. [onFailure] is told when the fix throws; nobody is unless
  /// it is given.
  FixProducer(
    this.adapter,
    this.fix, {
    required super.context,
    void Function(RuleFailure failure) onFailure = _tellNobody,
  }) : _onFailure = onFailure,
       fixKind = FixKind(
         '$_idPrefix${adapter.rule.name}',
         DartFixKindPriority.standard,
         fix.description,
       );

  static const _idPrefix = 'assay.fix.';

  /// The plugin adapter of the rule whose fix this wrapper presents.
  final RuleAdapter adapter;

  /// The rule whose fix this wrapper presents.
  Rule get rule => adapter.rule;

  /// The fix this wrapper presents.
  final RuleFix fix;

  final void Function(RuleFailure failure) _onFailure;

  static void _tellNobody(RuleFailure failure) {}

  @override
  final FixKind fixKind;

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  /// Writes the edits of [fix] for the violation the diagnostic stands for.
  ///
  /// The edits are the ones `assay fix` applies: they are written by
  /// [fixEditsAt] as there, and then handed to [builder] as they are. Where
  /// the fix is not available for the violation, or the rule does not
  /// judge the file, there are none, and the editor is offered nothing. Whatever the fix throws ends here, as whatever a rule throws ends in
  /// the plugin adapter: the editor then offers no fix there, nothing of a
  /// fix that failed half-way is offered, nothing reaches the analysis
  /// server, and the failure goes to whoever the wrapper was told to tell.
  @override
  Future<void> compute(ChangeBuilder builder) async {
    final diagnostic = this.diagnostic;
    if (diagnostic == null) return;
    final unit = ResolvedUnit.of(unitResult);
    final parameters = adapter.parametersFor(unit);
    if (parameters == null) return;
    final site = FixSite(
      unit: unit,
      offset: diagnostic.offset,
      length: diagnostic.length,
      parameters: parameters,
    );
    final List<FixEdit> edits;
    try {
      edits = await fixEditsAt(site, fix, unitResult.session);
    } on Object catch (error, stackTrace) {
      _onFailure((
        rule: rule,
        path: file,
        error: error,
        stackTrace: stackTrace,
      ));
      return;
    }
    if (edits.isEmpty) return;
    await builder.addDartFileEdit(file, (written) {
      // In the order of the file, so that two insertions at one place keep
      // the order the fix gave them.
      for (final edit in edits.reversed) {
        written.addSimpleReplacement(
          SourceRange(edit.offset, edit.length),
          edit.replacement,
        );
      }
    });
  }
}
