import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports the name of a positional field of a record type:
/// `(int count, String label) tally()`. The name belongs to no part of
/// the type, so nothing can read the field by it: the field is still
/// `$1`, and `tally().count` does not compile. A name that reads like a
/// getter and is none promises what the record does not give.
///
/// A named field, `({int count, String label})`, is not reported: its
/// name is how it is read.
///
/// A violation covers the name. Its fix deletes it, where no comment
/// stands between it and its type; making the field named instead
/// changes every place that builds or reads the record, and is the
/// author's to choose.
final class NamedPositionalRecordField extends Rule {
  /// Creates the rule.
  const NamedPositionalRecordField();

  @override
  String get name => 'named_positional_record_field';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This positional field of a record has a name, but nothing can read '
      'the field by it.';

  @override
  String get howToFix =>
      'Delete the name, or make the field a named one if it is to be read '
      'by its name.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the name',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    unit.unit.accept(_PositionalNames(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each positional field of a record type that has
/// one.
final class _PositionalNames extends RecursiveAstVisitor<void> {
  _PositionalNames(this._names);

  final List<Token> _names;

  @override
  void visitRecordTypeAnnotation(RecordTypeAnnotation node) {
    for (final field in node.positionalFields) {
      if (field.name case final name?) _names.add(name);
    }
    super.visitRecordTypeAnnotation(node);
  }
}

/// What a fix deletes for the violation at [site]: the name with the
/// space before it, or `null` where nothing is to be deleted there.
SourceRange? _deletionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(offset: site.offset);
  final field = node
      ?.thisOrAncestorOfType<RecordTypeAnnotationPositionalField>();
  final name = field?.name;
  if (field == null || name == null || name.offset != site.offset) {
    return null;
  }
  if (name.precedingComments != null) return null;
  final start = field.type.end;
  return SourceRange(start, name.end - start);
}

bool _isDeletable(FixSite site) => _deletionAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_deletionAt(site) case final range?) builder.addDeletion(range);
}
