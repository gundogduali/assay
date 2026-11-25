import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a record type written with a field that is itself a record
/// type: `(int, (String, bool))`, `({(int, int) range})`. A reader reaches
/// the inner values as `$2.$1` or `range.$2`, and no name tells what the
/// inner record holds.
///
/// Only a record type written as the type of a field counts, nullable or
/// not; a record inside a type argument, `(int, List<(int, int)>)`, or
/// one named by a `typedef` is not reported, nor is a record value
/// without a written type. A record type that is itself a field of a
/// record type is reported with the outer one, once.
///
/// A violation covers the outer record type. There is no fix: the name
/// the inner record deserves, of a `typedef` or a class, is the author's.
final class RecordInsideRecord extends Rule {
  /// Creates the rule.
  const RecordInsideRecord();

  @override
  String get name => 'record_inside_record';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This record type holds another record type as a field, whose values '
      'have no name to be read by.';

  @override
  String get howToFix =>
      'Name the inner record with a typedef or a class, or make its fields '
      'fields of the outer record.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final records = <RecordTypeAnnotation>[];
    unit.unit.accept(_NestedRecords(records));
    return [for (final record in records) violationAt(unit, record)];
  }
}

/// Collects each outermost record type that has a field of a record type.
final class _NestedRecords extends RecursiveAstVisitor<void> {
  _NestedRecords(this._records);

  final List<RecordTypeAnnotation> _records;

  @override
  void visitRecordTypeAnnotation(RecordTypeAnnotation node) {
    if (_fieldsOf(node).any((field) => field.type is RecordTypeAnnotation) &&
        node.parent is! RecordTypeAnnotationField) {
      _records.add(node);
    }
    super.visitRecordTypeAnnotation(node);
  }

  static List<RecordTypeAnnotationField> _fieldsOf(RecordTypeAnnotation node) =>
      [...node.positionalFields, ...?node.namedFields?.fields];
}
