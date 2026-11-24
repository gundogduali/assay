/// The fix of `overwritten_before_read`: it deletes a write whose value is
/// lost, where nothing else is lost with it.
library;

import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/source_lines.dart';

/// The edit of the fix at one violation.
typedef _Edit = void Function(DartFileEditBuilder builder);

/// Whether the fix can delete the write at [site]: its value is
/// repeatable, so evaluating it did nothing, and a declaration keeps a
/// written type once its value is gone.
bool isLostWriteDeletable(FixSite site) => _deletionAt(site) != null;

/// Deletes the write at [site]: the statement of an assignment with its
/// line, or the value of a declaration, writing the variable's type where
/// `var` stood.
void deleteLostWrite(FixSite site, DartFileEditBuilder builder) {
  _deletionAt(site)?.call(builder);
}

_Edit? _deletionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  bool covers(AstNode candidate) =>
      candidate.offset == site.offset && candidate.length == site.length;
  for (var at = node; at != null; at = at.parent) {
    if (at is VariableDeclaration && covers(at)) return _valueDeletion(at);
    if (at is AssignmentExpression && covers(at)) {
      return _statementDeletion(at, site.unit.content);
    }
  }
  return null;
}

/// Deletes the value of [declared], or `null` where it is not repeatable or
/// no type could be written for `var`.
_Edit? _valueDeletion(VariableDeclaration declared) {
  final value = declared.initializer;
  final list = declared.parent;
  if (value == null ||
      !isRepeatable(value) ||
      list is! VariableDeclarationList) {
    return null;
  }
  final valueRange = SourceRange(
    declared.name.end,
    value.end - declared.name.end,
  );
  if (list.type != null) {
    return (builder) => builder.addDeletion(valueRange);
  }
  final keyword = list.keyword;
  final type = _typeWrittenFor(declared, list);
  if (keyword == null || type == null) return null;
  return (builder) => builder.addSimpleReplacement(
    SourceRange(keyword.offset, value.end - keyword.offset),
    '$type ${declared.name.lexeme}',
  );
}

/// The type to write for [declared] in place of the `var` of [list], or
/// `null` where [list] has no `var`, declares more than one variable, or
/// the type cannot be written without an import.
String? _typeWrittenFor(
  VariableDeclaration declared,
  VariableDeclarationList list,
) {
  final type = declared.declaredFragment?.element.type;
  if (list.keyword?.type != Keyword.VAR ||
      list.variables.length != 1 ||
      type == null ||
      !_isWrittenWithoutImport(type)) {
    return null;
  }
  return type.getDisplayString();
}

/// Whether [type] is a class of the core library, and so are its type
/// arguments: its name can then be written in any file.
bool _isWrittenWithoutImport(DartType type) =>
    type is InterfaceType &&
    type.element.library.isDartCore &&
    type.typeArguments.every(_isWrittenWithoutImport);

/// Deletes the statement of [assignment], with its line where nothing else
/// stands on it, or `null` where its value is not repeatable.
_Edit? _statementDeletion(AssignmentExpression assignment, String text) {
  final statement = assignment.parent;
  if (statement is! ExpressionStatement ||
      !isRepeatable(assignment.rightHandSide)) {
    return null;
  }
  final aloneOnItsLines =
      indentationAt(text, statement.offset) != null &&
      text
          .substring(statement.end, lineEndAt(text, statement.end))
          .trim()
          .isEmpty;
  if (!aloneOnItsLines) {
    return (builder) =>
        builder.addDeletion(SourceRange(statement.offset, statement.length));
  }
  final start = lineStartAt(text, statement.offset);
  final lineEnd = lineEndAt(text, statement.end);
  final end = lineEnd == text.length
      ? lineEnd
      : lineEnd + lineBreakOf(text).length;
  return (builder) => builder.addDeletion(SourceRange(start, end - start));
}
