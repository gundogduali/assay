import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each public top-level or static variable that is neither `final`
/// nor `const`.
///
/// A static variable is a static field of a class, a mixin, an enum, an
/// extension or an extension type. One declaration can declare several
/// variables: each of them is a violation of its own.
///
/// A variable that only its own library can name is not reported: one whose
/// name is private, and a static field of a declaration whose name is
/// private or that has no name, an unnamed extension.
///
/// The rule looks at the declaration only: at whether the variable can be
/// assigned again, not at whether the object it holds can change. An
/// instance field and a local variable are no global state and are not
/// reported.
///
/// Each violation covers the name of the variable.
final class AvoidGlobalMutableState extends Rule {
  /// Creates the rule.
  const AvoidGlobalMutableState();

  @override
  String get name => 'avoid_global_mutable_state';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This top-level or static variable can be assigned from anywhere in '
      'the program: it is global mutable state.';

  @override
  String get howToFix =>
      "Make the variable 'final' or 'const', or keep the state in an object "
      'that is passed to the code that needs it.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    unit.unit.accept(_GlobalVariableCollector(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of every public top-level or static variable that is
/// neither `final` nor `const`, in source order.
final class _GlobalVariableCollector extends RecursiveAstVisitor<void> {
  _GlobalVariableCollector(this._names);

  final List<Token> _names;

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    _judge(node.variables);
    super.visitTopLevelVariableDeclaration(node);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (node.isStatic && !_isOfPrivateDeclaration(node)) _judge(node.fields);
    super.visitFieldDeclaration(node);
  }

  void _judge(VariableDeclarationList variables) {
    if (variables.isFinal || variables.isConst) return;
    for (final variable in variables.variables) {
      if (!_isPrivate(variable.name.lexeme)) _names.add(variable.name);
    }
  }

  /// Whether [field] is a member of a declaration that only its own library
  /// can name: one with a private name, or an extension with no name.
  static bool _isOfPrivateDeclaration(FieldDeclaration field) {
    final name = field
        .thisOrAncestorOfType<CompilationUnitMember>()
        ?.declaredFragment
        ?.element
        .name;
    return name == null || _isPrivate(name);
  }

  static bool _isPrivate(String name) => name.startsWith('_');
}
