import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each parameter that the body of its declaration never uses.
///
/// A declaration is a function, top-level or local, a method, a setter, an
/// operator or a constructor. Its body is what it runs: the block or the
/// expression after `=>`, and for a constructor its initializers as well. A
/// parameter is used when its name stands anywhere in there, whether it is
/// read, assigned, passed on or named in a nested function. The documentation
/// comment of the declaration is no part of its body.
///
/// Not judged, because nothing there chose the parameter or nothing there
/// could use it:
///
/// - the parameters of an override: a member that overrides one of a
///   superclass, a mixin or an interface, with or without the annotation;
/// - a parameter whose name is made of underscores only, such as `_`;
/// - the parameters of a declaration with no body: an abstract member, an
///   external declaration, a factory constructor that redirects;
/// - an initializing formal, `this.x`, and a super parameter, `super.x`,
///   which are used by being declared;
/// - the parameters of a function literal, whose signature is given by the
///   place it is passed to, and those of a function type;
/// - the parameters of a function, a method or a constructor that is used
///   as a value somewhere in the same file: handed on as an argument,
///   stored, returned or compared, and not called there. Whoever takes it
///   expects the signature it has.
///
/// A use as a value is a name that resolves to the declaration and does not
/// stand directly before the argument list of a call of it, nor before the
/// `call` by which a function is called like an object, or a constructor
/// named without arguments, `Label.new`. Only the compilation unit the rule
/// judges is read for such uses: one in another file, also in another part
/// of the same library, exempts nothing. A name in a documentation comment
/// is no use.
///
/// Each violation covers the name of the parameter.
final class AvoidUnusedParameters extends Rule {
  /// Creates the rule.
  const AvoidUnusedParameters();

  @override
  String get name => 'avoid_unused_parameters';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This parameter is never used in the body of its declaration: every '
      'caller passes a value that changes nothing.';

  @override
  String get howToFix =>
      'Remove the parameter and its argument at every call, or use it; where '
      "the signature is fixed from outside, name a positional parameter '_'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    final handedOn = <Element>{};
    unit.unit.accept(_ValueUseCollector(handedOn));
    unit.unit.accept(_UnusedParameterCollector(names, handedOn));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of every parameter that the body of its declaration
/// never uses, in source order.
final class _UnusedParameterCollector extends RecursiveAstVisitor<void> {
  _UnusedParameterCollector(this._names, this._handedOn);

  final List<Token> _names;

  /// The functions, methods and constructors that the compilation unit uses
  /// as a value.
  final Set<Element> _handedOn;

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    final function = node.functionExpression;
    if (_runsCode(function.body) && !_isHandedOn(node.declaredFragment)) {
      _judge(function.parameters, [function.body]);
    }
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final isJudged =
        _runsCode(node.body) &&
        !_isOverride(node) &&
        !_isHandedOn(node.declaredFragment);
    if (isJudged) _judge(node.parameters, [node.body]);
    super.visitMethodDeclaration(node);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    // A generative constructor with no body still runs its initializers. A
    // factory constructor with no body redirects: its parameters are those
    // of the constructor it names.
    final isJudged =
        node.externalKeyword == null &&
        (node.factoryKeyword == null || _runsCode(node.body)) &&
        !_isHandedOn(node.declaredFragment);
    if (isJudged) {
      _judge(node.parameters, [...node.initializers, node.body]);
    }
    super.visitConstructorDeclaration(node);
  }

  /// Adds the name of each of [parameters] that nothing in [body] uses.
  void _judge(FormalParameterList? parameters, List<AstNode> body) {
    if (parameters == null) return;
    final judged = [
      for (final parameter in parameters.parameters)
        if (parameter is RegularFormalParameter)
          if (parameter.name case final name? when !_isWildcard(name))
            (name: name, element: parameter.declaredFragment?.element),
    ];
    if (judged.isEmpty) return;

    final used = <Element>{};
    final uses = _UseCollector(used);
    for (final node in body) {
      node.accept(uses);
    }
    for (final (:name, :element) in judged) {
      if (element != null && !used.contains(element)) _names.add(name);
    }
  }

  /// Whether the declaration that [declared] is of is used as a value in
  /// the compilation unit.
  bool _isHandedOn(Fragment? declared) => _handedOn.contains(declared?.element);

  /// Whether [body] holds code: a block or an expression. The body of an
  /// abstract or external declaration holds none.
  static bool _runsCode(FunctionBody body) =>
      body is BlockFunctionBody || body is ExpressionFunctionBody;

  /// Whether [node] overrides a member of a superclass, a mixin or an
  /// interface of the type it is declared in.
  static bool _isOverride(MethodDeclaration node) {
    final member = node.declaredFragment?.element;
    if (member == null || member.isStatic) return false;
    final owner = member.enclosingElement;
    final name = Name.forElement(member);
    if (owner is! InterfaceElement || name == null) return false;
    return owner.getOverridden(name)?.isNotEmpty ?? false;
  }

  /// Whether [name] is made of underscores only.
  static bool _isWildcard(Token name) =>
      name.lexeme.replaceAll('_', '').isEmpty;
}

/// Collects the element of every name that is used in the nodes it visits.
final class _UseCollector extends RecursiveAstVisitor<void> {
  _UseCollector(this._used);

  final Set<Element> _used;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element;
    if (element != null) _used.add(element);
  }

  @override
  void visitAssignedVariablePattern(AssignedVariablePattern node) {
    final element = node.element;
    if (element != null) _used.add(element);
  }
}

/// Collects the element of every function, method and constructor that the
/// nodes it visits use as a value: name without calling.
final class _ValueUseCollector extends RecursiveAstVisitor<void> {
  _ValueUseCollector(this._handedOn);

  final Set<Element> _handedOn;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element?.baseElement;
    final isFunction =
        element is TopLevelFunctionElement ||
        element is LocalFunctionElement ||
        element is MethodElement;
    if (element != null && isFunction && !_isCalled(node)) {
      _handedOn.add(element);
    }
  }

  @override
  void visitConstructorReference(ConstructorReference node) {
    final constructor = node.constructorName.element?.baseElement;
    if (constructor != null) _handedOn.add(constructor);
    super.visitConstructorReference(node);
  }

  /// A name in a documentation comment uses nothing.
  @override
  void visitComment(Comment node) {}

  /// Whether [name] stands directly before the argument list of a call, or
  /// names the function whose `call` is called: `onEvent.call(event)`.
  static bool _isCalled(SimpleIdentifier name) {
    final parent = name.parent;
    if (parent is MethodInvocation && parent.methodName == name) return true;
    // The name may end a longer one: `this.onEvent`, `Probe.onStart`.
    final named = switch (parent) {
      PrefixedIdentifier(:final identifier) when identifier == name => parent,
      PropertyAccess(:final propertyName) when propertyName == name => parent,
      _ => name,
    };
    final call = named.parent;
    return call is MethodInvocation &&
        call.realTarget == named &&
        call.methodName.name == _callMethod &&
        call.methodName.element == null;
  }

  /// The method by which a function is called like an object.
  static const _callMethod = 'call';
}
