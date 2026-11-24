/// What every file of a library writes, as the rules on fields that
/// nothing assigns see it.
///
/// A private name can be written by any file of its library: the file that
/// declares it and each of its parts, generated parts included. The file
/// under judgement is read from its resolved syntax tree; every other file
/// of the library is parsed from its text, since a rule is given only the
/// one resolved file. Names are compared as text, so a write of another
/// declaration of the same name counts as well: a rule that reports what
/// nothing writes stays silent rather than guess.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';

/// The names that the files of one library give a value to.
final class LibraryWrites {
  LibraryWrites._(this._written, this._otherTexts, {required this.isWhole});

  /// The names that the files of the library of [unit] write.
  factory LibraryWrites.of(ResolvedUnit unit) {
    final written = <String>{};
    unit.unit.accept(_WrittenNames(written));
    final otherTexts = <String>[];
    var isWhole = true;
    for (final fragment in unit.libraryElement.fragments) {
      if (fragment == unit.unit.declaredFragment) continue;
      if (!fragment.source.exists()) {
        isWhole = false;
        continue;
      }
      final text = fragment.source.contents.data;
      otherTexts.add(text);
      parseString(
        content: text,
        throwIfDiagnostics: false,
      ).unit.accept(_WrittenNames(written));
    }
    return LibraryWrites._(written, otherTexts, isWhole: isWhole);
  }

  final Set<String> _written;

  /// The text of each file of the library other than the one judged.
  final List<String> _otherTexts;

  /// Whether every file of the library could be read. Where one could not,
  /// any name may be written in it.
  final bool isWhole;

  /// Whether a file of the library may give [name] a value: by an
  /// assignment, an increment or a decrement, a field formal parameter or
  /// a field initializer of a constructor.
  bool mayWrite(String name) => !isWhole || _written.contains(name);

  /// Whether [name] is written as a word in a file of the library other
  /// than the one judged, or such a file could not be read.
  bool isMentionedElsewhere(String name) {
    final word = RegExp(
      r'(?<![\w$])'
      '${RegExp.escape(name)}'
      r'(?![\w$])',
    );
    return !isWhole || _otherTexts.any(word.hasMatch);
  }
}

/// Collects each name given a value in the nodes it visits.
final class _WrittenNames extends RecursiveAstVisitor<void> {
  _WrittenNames(this._names);

  final Set<String> _names;

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _add(node.leftHandSide);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitPrefixExpression(PrefixExpression node) {
    if (_isStep(node.operator)) _add(node.operand);
    super.visitPrefixExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    if (_isStep(node.operator)) _add(node.operand);
    super.visitPostfixExpression(node);
  }

  @override
  void visitFieldFormalParameter(FieldFormalParameter node) {
    _names.add(node.name.lexeme);
    super.visitFieldFormalParameter(node);
  }

  @override
  void visitConstructorFieldInitializer(ConstructorFieldInitializer node) {
    _names.add(node.fieldName.name);
    super.visitConstructorFieldInitializer(node);
  }

  void _add(Expression target) {
    final name = switch (target) {
      SimpleIdentifier(:final name) => name,
      PrefixedIdentifier(:final identifier) => identifier.name,
      PropertyAccess(:final propertyName) => propertyName.name,
      _ => null,
    };
    if (name != null) _names.add(name);
  }

  static bool _isStep(Token operator) =>
      operator.type == TokenType.PLUS_PLUS ||
      operator.type == TokenType.MINUS_MINUS;
}
