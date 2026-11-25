/// The private `late` variables of a compilation unit that have no
/// initializer and that nothing in their library assigns.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rules/library_writes.dart';

/// The name of each private `late` field, static or not, and private
/// `late` top-level variable of [unit] that has no initializer and that no
/// file of its library assigns, with whether the library reads it.
///
/// An abstract or an external one is left out, and so is a field of a
/// class that declares a `noSuchMethod`. A read is a name in [unit] that
/// resolves to the variable, or the name as a word in another file of the
/// library, which cannot be resolved here.
Map<Token, bool> unassignedLateVariablesOf(ResolvedUnit unit) {
  final candidates = <Token, VariableElement>{};
  unit.unit.accept(_Candidates(candidates));
  if (candidates.isEmpty) return const {};
  final writes = LibraryWrites.of(unit);
  final unwritten = {
    for (final MapEntry(key: name, value: variable) in candidates.entries)
      if (!writes.mayWrite(name.lexeme)) variable: name,
  };
  if (unwritten.isEmpty) return const {};
  final read = <VariableElement>{};
  unit.unit.accept(_Reads(unwritten.keys.toSet(), read));
  return {
    for (final MapEntry(key: variable, value: name) in unwritten.entries)
      name: read.contains(variable) || writes.isMentionedElsewhere(name.lexeme),
  };
}

/// Collects each private `late` field or top-level variable without an
/// initializer that is no abstract or external one, by its name.
final class _Candidates extends RecursiveAstVisitor<void> {
  _Candidates(this._found);

  final Map<Token, VariableElement> _found;

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (node.abstractKeyword == null &&
        node.externalKeyword == null &&
        !_declaresNoSuchMethod(node.parent)) {
      _addFrom(node.fields);
    }
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    if (node.externalKeyword == null) _addFrom(node.variables);
  }

  void _addFrom(VariableDeclarationList list) {
    if (!list.isLate) return;
    for (final variable in list.variables) {
      final element = variable.declaredFragment?.element;
      if (variable.initializer == null &&
          variable.name.lexeme.startsWith('_') &&
          element is VariableElement) {
        _found[variable.name] = element;
      }
    }
  }

  static bool _declaresNoSuchMethod(AstNode? owner) {
    final members = switch (owner) {
      ClassBody(:final members) => members,
      _ => const <ClassMember>[],
    };
    return members.any(
      (member) =>
          member is MethodDeclaration && member.name.lexeme == 'noSuchMethod',
    );
  }
}

/// Collects each of the variables it is given that a name it visits reads.
final class _Reads extends RecursiveAstVisitor<void> {
  _Reads(this._variables, this._read);

  final Set<VariableElement> _variables;
  final Set<VariableElement> _read;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element case PropertyAccessorElement(
      :final variable,
    ) when _variables.contains(variable)) {
      _read.add(variable);
    }
    super.visitSimpleIdentifier(node);
  }
}
