import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';

/// The helpers of one file: the functions, the methods and the variables
/// with an initializer that the compilation unit declares, each with the
/// code a use of it can run; and which of its variables and getters hold
/// what the file says they hold.
final class FileHelpers {
  FileHelpers._();

  /// Reads the helpers that [unit] declares, at any depth.
  factory FileHelpers.of(CompilationUnit unit) {
    final helpers = FileHelpers._();
    unit.accept(_HelperCollector(helpers));
    return helpers;
  }

  /// The code of each helper that a name resolves to by itself: a function,
  /// top-level or local, a static method, and a variable that is no instance
  /// field.
  final Map<Element, AstNode> _resolved = {};

  /// The code of the instance members, by name: which of those of one name
  /// runs is decided by the object.
  final Map<String, List<AstNode>> _instanceMembers = {};

  /// The variables that the file declares with an initializer, and the
  /// getters it declares with a body.
  final Set<Element> _valued = {};

  /// The local variables that the file gives a value after their
  /// declaration.
  final Set<Element> _assigned = {};

  /// The code of every helper that [name] can stand for; empty when it
  /// stands for nothing the file declares.
  Iterable<AstNode> namedBy(SimpleIdentifier name) {
    final element = name.element?.baseElement;
    if (element == null || isInstanceMember(element)) {
      return _instanceMembers[name.name] ?? const [];
    }
    final variable = element is PropertyAccessorElement
        ? element.variable
        : null;
    return [?_resolved[element] ?? _resolved[variable]];
  }

  /// The code of every instance member that the file declares under [name].
  Iterable<AstNode> instanceMembersNamed(String name) =>
      _instanceMembers[name] ?? const [];

  /// Whether the file says what [element], a variable or a getter, holds
  /// wherever it is read: a getter with a body, or a variable with an
  /// initializer that nothing gives another value. A variable that is
  /// neither final nor a constant counts only when it is a local one that
  /// the file never assigns to.
  ///
  /// The code that says it is what [namedBy] gives for a name of [element].
  bool saysValueOf(Element element) {
    if (_valued.contains(element)) return _isSettled(element);
    final variable = element is PropertyAccessorElement
        ? element.variable
        : null;
    return _valued.contains(variable) && _isSettled(variable);
  }

  bool _isSettled(Element? element) =>
      element is! VariableElement ||
      element.isFinal ||
      element.isConst ||
      (element is LocalVariableElement && !_assigned.contains(element));

  /// Whether [element] is a member that an object has: a method, a getter, a
  /// setter or a field of a type or an extension that is not static.
  static bool isInstanceMember(Element element) => switch (element) {
    MethodElement(:final isStatic) ||
    FieldElement(:final isStatic) => !isStatic,
    PropertyAccessorElement(:final isStatic, :final enclosingElement) =>
      enclosingElement is InstanceElement && !isStatic,
    _ => false,
  };
}

/// Collects the helpers that a compilation unit declares.
final class _HelperCollector extends RecursiveAstVisitor<void> {
  _HelperCollector(this._helpers);

  final FileHelpers _helpers;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    final element = node.declaredFragment?.element;
    _add(element, node.name, node.functionExpression);
    if (node.isGetter) _helpers._valued.addAll([?element]);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final element = node.declaredFragment?.element;
    _add(element, node.name, node);
    if (node.isGetter && node.body is! EmptyFunctionBody) {
      _helpers._valued.addAll([?element]);
    }
    super.visitMethodDeclaration(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;
    if (initializer != null) {
      final element = node.declaredFragment?.element;
      _add(element, node.name, initializer);
      _helpers._valued.addAll([?element]);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _helpers._assigned.addAll([?node.writeElement]);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitAssignedVariablePattern(AssignedVariablePattern node) {
    _helpers._assigned.addAll([?node.element]);
    super.visitAssignedVariablePattern(node);
  }

  /// Adds [code] as what a use of the helper [element], declared under
  /// [name], can run.
  void _add(Element? element, Token name, AstNode code) {
    if (element == null) return;
    if (FileHelpers.isInstanceMember(element)) {
      (_helpers._instanceMembers[name.lexeme] ??= []).add(code);
    } else {
      _helpers._resolved[element] = code;
    }
  }
}
