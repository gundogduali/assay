import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/call_facts.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/declaration_syntax.dart';
import 'package:assay_cli/src/cross_file/element_keys.dart';
import 'package:assay_cli/src/cross_file/nullable_returns.dart';

/// The key of the parameter of the function known by [function] at
/// [position] among its parameters, or named [name] when it is named.
String parameterKeyOf(String function, {int? position, String? name}) =>
    name == null ? '$function(${position ?? ''})' : '$function({$name})';

/// One value that a call passes: the key of the parameter it is passed to,
/// its static type, and whether it is the literal `null`.
typedef _Given = ({String parameter, DartType? type, bool isNull});

/// What the one walk over a file notes of its calls (see [CallFacts]), as
/// the walk that collects the file's code facts hands it each declaration
/// and each node.
final class CallNotes {
  /// Creates the notes of a file, whose lines [_lineInfo] knows and whose
  /// types [_typeSystem] tells apart.
  CallNotes(this._lineInfo, this._typeSystem);

  final LineInfo _lineInfo;
  final TypeSystem _typeSystem;
  final _parameters = <ParameterFact>[];
  final _called = <String>{};
  final _callersUnseen = <String>{};
  final _givenMaybeNull = <String>{};
  final _givenNull = <String>{};
  final _givenOtherThanNull = <String>{};
  final _leftOut = <String>{};
  final _returns = <ReturnFact>[];

  /// What the notes hold.
  CallFacts get facts => CallFacts(
    parameters: List.unmodifiable(_parameters),
    called: _called,
    callersUnseen: _callersUnseen,
    givenMaybeNull: _givenMaybeNull,
    givenNull: _givenNull,
    givenOtherThanNull: _givenOtherThanNull,
    leftOut: _leftOut,
    returns: List.unmodifiable(_returns),
  );

  /// Notes the parameters declared nullable or optional of [node], which
  /// [function] is, when it is a function, a method or a constructor whose
  /// calls can be counted, and its return type when it is written nullable
  /// and gives no null; and, for a constructor, the constructor it calls in
  /// place of the code that calls it.
  void declare(Declaration node, DeclarationFact function) {
    if (node is ConstructorDeclaration) _noteConstructor(node);
    final parameters = _countableParametersOf(node);
    if (parameters == null) return;
    for (final (index, parameter) in parameters.parameters.indexed) {
      final fact = _parameterFactOf(parameter, index, function);
      if (fact != null) _parameters.add(fact);
    }
    final returnType = nonNullReturnTypeOf(node, _typeSystem);
    if (returnType != null) {
      _returns.add(ReturnFact(function: function, range: _rangeOf(returnType)));
    }
  }

  /// Notes the constructors of superclasses that the constructors of
  /// [type] which no code declares call: their callers are not seen.
  void declareType(InterfaceElement type) {
    for (final constructor in type.constructors) {
      if (!constructor.isOriginDeclaration) {
        _callersUnseen.addAll([?_keyOfDeclared(constructor.superConstructor)]);
      }
    }
  }

  /// Notes the call that [node] is, or the use of a function as a value;
  /// [within] are the keys of the declarations the walk is inside of.
  void note(AstNode node, List<String> within) {
    if (_invocationOf(node) ?? _otherCallOf(node) case (
      final callee,
      final arguments,
    )) {
      _noteCall(callee, arguments, within);
    } else if (_valueOf(node) case final value?) {
      if (node.thisOrAncestorOfType<CommentReference>() == null) {
        _callersUnseen.addAll([?_keyOfDeclared(value)]);
      }
    }
  }

  void _noteCall(
    Element? callee,
    List<Argument> arguments,
    List<String> within,
  ) {
    if (callee is! ExecutableElement || callee is PropertyAccessorElement) {
      return;
    }
    final key = keyOf(callee)?.key;
    if (key == null) return;
    _call(callee, key, within, _givenBy(arguments, key));
  }

  /// Notes a call of [callee], known by [key], that passes [given].
  void _call(
    ExecutableElement callee,
    String key,
    List<String> within,
    List<_Given> given,
  ) {
    if (callee case ConstructorElement(isOriginMixinApplication: true)) {
      _callersUnseen.addAll([?_keyOfDeclared(callee)]);
      return;
    }
    if (!within.contains(key)) _called.add(key);
    final passed = <String>{};
    for (final (:parameter, :type, :isNull) in given) {
      passed.add(parameter);
      if (!_cannotBeNull(type)) _givenMaybeNull.add(parameter);
      (isNull ? _givenNull : _givenOtherThanNull).add(parameter);
    }
    for (final (position, parameter)
        in callee.baseElement.formalParameters.indexed) {
      final parameterKey = parameter.isNamed
          ? parameterKeyOf(key, name: parameter.name)
          : parameterKeyOf(key, position: position);
      if (!passed.contains(parameterKey)) _leftOut.add(parameterKey);
    }
  }

  /// Notes the call that the generative constructor [node] makes of the
  /// constructor of its superclass, with the arguments of its `super`
  /// initializer and its super parameters; or, for a factory constructor
  /// that redirects, that the callers of the constructor it redirects to
  /// are not seen.
  void _noteConstructor(ConstructorDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null) return;
    if (element.isFactory) {
      _callersUnseen.addAll([?_keyOfDeclared(element.redirectedConstructor)]);
      return;
    }
    final superConstructor = element.superConstructor?.baseElement;
    final key = keyOf(superConstructor)?.key;
    if (superConstructor == null || key == null) return;
    final explicit = node.initializers
        .whereType<SuperConstructorInvocation>()
        .firstOrNull;
    _call(superConstructor, key, const [], [
      ..._givenBy(explicit?.argumentList.arguments ?? const [], key),
      ..._superParametersOf(element, superConstructor, key),
    ]);
  }

  /// What [arguments] pass to the function known by [key].
  static List<_Given> _givenBy(List<Argument> arguments, String key) {
    var position = 0;
    return [
      for (final argument in arguments)
        switch (argument) {
          NamedArgument(:final name, :final argumentExpression) => (
            parameter: parameterKeyOf(key, name: name.lexeme),
            type: argumentExpression.staticType,
            isNull: _isNullLiteral(argumentExpression),
          ),
          _ => (
            parameter: parameterKeyOf(key, position: position++),
            type: argument.argumentExpression.staticType,
            isNull: _isNullLiteral(argument.argumentExpression),
          ),
        },
    ];
  }

  static bool _isNullLiteral(Expression expression) =>
      expression.unParenthesized is NullLiteral;

  /// What the super parameters of [constructor] pass to [superConstructor],
  /// known by [key]: each the value of its own type.
  Iterable<_Given> _superParametersOf(
    ConstructorElement constructor,
    ConstructorElement superConstructor,
    String key,
  ) sync* {
    final targets = superConstructor.formalParameters;
    for (final parameter in constructor.formalParameters) {
      if (parameter is! SuperFormalParameterElement) continue;
      final target = parameter.superConstructorParameter?.baseElement;
      if (target == null) continue;
      yield (
        parameter: target.isNamed
            ? parameterKeyOf(key, name: target.name)
            : parameterKeyOf(key, position: targets.indexOf(target)),
        type: parameter.type,
        isNull: false,
      );
    }
  }

  /// The fact of [parameter], at [position] among the parameters of
  /// [function], where it is written nullable or is optional.
  ParameterFact? _parameterFactOf(
    FormalParameter parameter,
    int position,
    DeclarationFact function,
  ) {
    final name = parameter.name;
    final isWrittenNullable = _isWrittenNullable(parameter);
    if (name == null || !(isWrittenNullable || parameter.isOptional)) {
      return null;
    }
    final defaultValue = parameter.defaultClause?.value;
    return ParameterFact(
      key: parameter.isNamed
          ? parameterKeyOf(function.key, name: name.lexeme)
          : parameterKeyOf(function.key, position: position),
      name: name.lexeme,
      function: function,
      range: _rangeOf(name),
      isWrittenNullable: isWrittenNullable,
      isOptional: parameter.isOptional,
      hasDefaultThatIsNotNull:
          defaultValue != null && _cannotBeNull(defaultValue.staticType),
      hasDefault: defaultValue != null,
      isLeftOutByConvention: isLeftOutByConvention(parameter),
      isKeptAlive: parameter.metadata.any(keepsAlive),
    );
  }

  ViolationRange _rangeOf(SyntacticEntity name) {
    final start = _lineInfo.getLocation(name.offset);
    final end = _lineInfo.getLocation(name.end);
    return ViolationRange(
      startLine: start.lineNumber,
      startColumn: start.columnNumber,
      endLine: end.lineNumber,
      endColumn: end.columnNumber,
    );
  }

  bool _cannotBeNull(DartType? type) =>
      type != null && _typeSystem.isNonNullable(type);
}

/// The key of [executable], or for the constructor of a mixin
/// application, which no code declares, of the declared constructor it
/// forwards to.
String? _keyOfDeclared(ExecutableElement? executable) {
  var declared = executable?.baseElement;
  while (declared is ConstructorElement && declared.isOriginMixinApplication) {
    declared = declared.superConstructor?.baseElement;
  }
  return keyOf(declared)?.key;
}

/// The parameters of [node] when it is a function, a method or a
/// constructor whose calls the pass can count: not a getter, a setter or an
/// operator, which are not called with an argument list, nor a declaration
/// that is abstract or external, which another implementation stands
/// behind.
FormalParameterList? _countableParametersOf(Declaration node) => switch (node) {
  FunctionDeclaration(
    isGetter: false,
    isSetter: false,
    externalKeyword: null,
    :final functionExpression,
  ) =>
    functionExpression.parameters,
  MethodDeclaration(
    isGetter: false,
    isSetter: false,
    isOperator: false,
    externalKeyword: null,
    :final parameters,
    :final body,
  )
      when body is! EmptyFunctionBody =>
    parameters,
  ConstructorDeclaration(externalKeyword: null, :final parameters) =>
    parameters,
  _ => null,
};

/// Whether [parameter] is declared with a type that is written nullable,
/// with its `?`.
bool _isWrittenNullable(FormalParameter parameter) =>
    (parameter.functionTypedSuffix?.question ?? parameter.type?.question) !=
    null;

/// The callee and the arguments of [node] when it is an invocation.
(Element?, List<Argument>)? _invocationOf(AstNode node) => switch (node) {
  MethodInvocation(:final methodName, :final argumentList) => (
    methodName.element,
    argumentList.arguments,
  ),
  FunctionExpressionInvocation(:final element, :final argumentList) => (
    element,
    argumentList.arguments,
  ),
  DotShorthandInvocation(:final memberName, :final argumentList) => (
    memberName.element,
    argumentList.arguments,
  ),
  DotShorthandConstructorInvocation(:final element, :final argumentList) => (
    element,
    argumentList.arguments,
  ),
  _ => null,
};

/// The callee and the arguments of [node] when it calls a constructor
/// otherwise than by an invocation: a creation, a redirection, an
/// annotation and a value of an enum.
(Element?, List<Argument>)? _otherCallOf(AstNode node) => switch (node) {
  InstanceCreationExpression(:final constructorName, :final argumentList) => (
    constructorName.element,
    argumentList.arguments,
  ),
  RedirectingConstructorInvocation(:final element, :final argumentList) => (
    element,
    argumentList.arguments,
  ),
  Annotation(:final element, arguments: final arguments?) => (
    element,
    arguments.arguments,
  ),
  EnumConstantDeclaration(:final constructorElement, :final arguments) => (
    constructorElement,
    arguments?.argumentList.arguments ?? const [],
  ),
  _ => null,
};

/// The function, method or constructor that [node] uses as a value: a
/// tear-off, a function handed on as a callback, the implicit tear-off of
/// `call`, and a constructor named otherwise than to call it.
ExecutableElement? _valueOf(AstNode node) => switch (node) {
  ImplicitCallReference(:final element) => element,
  ConstructorName(:final element, :final parent)
      when parent is! InstanceCreationExpression =>
    element,
  SimpleIdentifier(:final element?, :final parent)
      when element is ExecutableElement &&
          element is! PropertyAccessorElement &&
          !_namesCallee(parent, node) =>
    element,
  _ => null,
};

/// Whether [node], a child of [parent], names what [parent] calls, or names
/// it without using it.
bool _namesCallee(AstNode? parent, SimpleIdentifier node) => switch (parent) {
  MethodInvocation(:final methodName) => methodName == node,
  DotShorthandInvocation(:final memberName) => memberName == node,
  ConstructorName() ||
  ConstructorSelector() ||
  ConstructorDeclaration() ||
  SuperConstructorInvocation() ||
  RedirectingConstructorInvocation() ||
  DotShorthandConstructorInvocation() ||
  Annotation() ||
  Combinator() => true,
  PrefixedIdentifier(parent: Annotation()) => true,
  _ => false,
};
