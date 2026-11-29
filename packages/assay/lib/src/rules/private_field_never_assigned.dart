import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/library_writes.dart';

/// Reports a private field that has no initializer, that nothing in its
/// library assigns, and that is read: every read of it gets null. The field
/// is an instance field or a static one, of a class, a mixin, an enum, an
/// extension or an extension type. A static field with a public name counts
/// as private where only its library can name its declaration: a private
/// one, or an extension without a name, that no public type alias of the
/// library names.
///
/// What a half-done change leaves behind: the code that gave the field its
/// value went, and the code that reads it stayed and handles a value that
/// never comes.
///
/// Only such a field is looked at, since only for one of those can every
/// writer be seen: they are all in its library. An instance field with a
/// public name is not, even of a private class: code of another library can
/// assign it through a public type the class implements. Every file of the library
/// is searched, the parts and the generated parts as well, and a write of
/// any declaration of the same name counts: an assignment, an increment, a
/// field formal parameter or a field initializer of a constructor. A field
/// that is not read is left to the analyzer's `unused_field`; a `late`
/// field to `avoid_late`, which says that nothing assigns it; a field with
/// an initializer to `prefer_final_fields`. An abstract or an external
/// field is not reported, nor a field of a class that declares a
/// `noSuchMethod`.
///
/// A violation covers the name of the field.
final class PrivateFieldNeverAssigned extends Rule {
  /// Creates the rule.
  const PrivateFieldNeverAssigned();

  @override
  String get name => 'private_field_never_assigned';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Nothing in this library assigns this private field and it has no '
      'initializer, so every read of it gets null.';

  @override
  String get howToFix =>
      'Assign the field where its value comes from, or remove it and the '
      'code that reads it.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final candidates = <Token, FieldElement>{};
    unit.unit.accept(_Candidates(candidates));
    if (candidates.isEmpty) return const [];
    final writes = LibraryWrites.of(unit);
    final unwritten = {
      for (final MapEntry(key: name, value: field) in candidates.entries)
        if (!writes.mayWrite(name.lexeme)) field: name,
    };
    if (unwritten.isEmpty) return const [];
    final read = <FieldElement>{};
    unit.unit.accept(_Reads(unwritten.keys.toSet(), read));
    return [
      for (final MapEntry(key: field, value: name) in unwritten.entries)
        if (read.contains(field) || writes.isMentionedElsewhere(name.lexeme))
          violationAt(unit, name),
    ];
  }
}

/// Collects each field that only its library can reach, of an instance or
/// static, without an initializer that is no `late`, abstract or external
/// field, by its name.
final class _Candidates extends RecursiveAstVisitor<void> {
  _Candidates(this._found);

  final Map<Token, FieldElement> _found;

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (node.abstractKeyword != null ||
        node.externalKeyword != null ||
        node.fields.isLate ||
        _declaresNoSuchMethod(node.parent)) {
      return;
    }
    for (final variable in node.fields.variables) {
      final element = variable.declaredFragment?.element;
      if (variable.initializer == null &&
          element is FieldElement &&
          _reachedOnlyFromItsLibrary(element)) {
        _found[variable.name] = element;
      }
    }
  }

  /// Whether only the library of [field] can name it: its name is private,
  /// or it is a static field of a declaration whose name is private or that
  /// has none, and no public type alias of the library names that
  /// declaration.
  static bool _reachedOnlyFromItsLibrary(FieldElement field) {
    if (field.isPrivate) return true;
    if (!field.isStatic) return false;
    final owner = field.enclosingElement;
    if (owner.name case final name? when !name.startsWith('_')) return false;
    return !owner.library.typeAliases.any(
      (alias) => alias.isPublic && alias.aliasedType.element == owner,
    );
  }

  static bool _declaresNoSuchMethod(AstNode? owner) {
    final body = switch (owner) {
      ClassBody(:final members) => members,
      _ => const <ClassMember>[],
    };
    return body.any(
      (member) =>
          member is MethodDeclaration && member.name.lexeme == 'noSuchMethod',
    );
  }
}

/// Collects each of the fields it is given that a name it visits reads.
final class _Reads extends RecursiveAstVisitor<void> {
  _Reads(this._fields, this._read);

  final Set<FieldElement> _fields;
  final Set<FieldElement> _read;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.element case PropertyAccessorElement(
      :final FieldElement variable,
    ) when _fields.contains(variable)) {
      _read.add(variable);
    }
    super.visitSimpleIdentifier(node);
  }
}
