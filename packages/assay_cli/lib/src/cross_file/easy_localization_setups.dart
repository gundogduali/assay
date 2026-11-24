import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay_cli/src/cross_file/element_keys.dart';
import 'package:assay_cli/src/cross_file/localization_facts.dart';

/// Whether [element] is declared in a library of easy_localization.
bool isOfEasyLocalization(Element? element) =>
    element?.library?.uri.toString().startsWith('package:easy_localization/') ??
    false;

/// The directory of the translation files that [node] gives
/// easy_localization, relative to the root of the package, where it is a
/// setup of easy_localization (see [translationSetupOf]) whose `path` is a
/// constant; `null` for any other. The asset checks take the files in it
/// as named.
String? easyLocalizationPathOf(AstNode node) => translationSetupOf(node)?.path;

/// The setup of easy_localization that [node] makes, or `null` where it
/// makes none.
///
/// A setup is a call of a constructor that hands its `path` on to the
/// constructor of the widget `EasyLocalization`: an instance creation of
/// the widget itself, an invocation of its constructor as the super
/// constructor of a subclass, an instance creation or a redirecting
/// invocation of a constructor of a subclass that forwards `path` to it
/// through a parameter `super.path` or by redirecting a factory. A call
/// that does not hand `path` on itself is none: the setup is where the
/// path is written.
TranslationSetupFact? translationSetupOf(AstNode node) {
  final (constructor, arguments) = switch (node) {
    InstanceCreationExpression(:final constructorName, :final argumentList) => (
      constructorName.element,
      argumentList,
    ),
    SuperConstructorInvocation(:final element, :final argumentList) ||
    RedirectingConstructorInvocation(
      :final element,
      :final argumentList,
    ) => (element, argumentList),
    _ => (null, null),
  };
  if (constructor == null || arguments == null) return null;
  final named = {
    for (final argument in arguments.arguments)
      if (argument case NamedArgument(
        :final name,
        :final argumentExpression,
      ) when _reaches(constructor, name.lexeme))
        name.lexeme: argumentExpression,
  };
  final path = named['path'];
  if (path == null) return null;
  return TranslationSetupFact(
    path: constantStringOf(path),
    fallbackLocale: _localeNameOf(named['fallbackLocale']),
    startLocale: _localeNameOf(named['startLocale']),
  );
}

/// The most constructors a parameter is followed through on its way to
/// the constructor of `EasyLocalization`.
const _mostSteps = 32;

/// Whether the named parameter [name] of [constructor] reaches the
/// parameter of the same name of the constructor of the widget
/// `EasyLocalization`: it is a parameter of that constructor, or it is
/// forwarded to it by a parameter `super.<name>` or by a factory that
/// redirects to another constructor, through any number of subclasses.
bool _reaches(ConstructorElement constructor, String name) {
  ConstructorElement? current = constructor.baseElement;
  for (var step = 0; current != null && step < _mostSteps; step++) {
    final parameter = current.formalParameters
        .where((each) => each.isNamed && each.name == name)
        .firstOrNull;
    if (parameter == null) return false;
    if (_isEasyLocalization(current.enclosingElement)) return true;
    current = switch (parameter) {
      _ when current.isFactory => current.redirectedConstructor?.baseElement,
      SuperFormalParameterElement() => current.superConstructor?.baseElement,
      _ => null,
    };
  }
  return false;
}

/// Whether [type] is the widget `EasyLocalization` of easy_localization.
bool _isEasyLocalization(Element type) =>
    type.name == 'EasyLocalization' && isOfEasyLocalization(type);

/// The value of [expression] where it is a constant string: a string
/// literal without interpolations, or a reference to a constant variable
/// whose value is a string. `null` for any other.
String? constantStringOf(Expression expression) {
  if (expression case StringLiteral(:final stringValue?)) return stringValue;
  final element = switch (expression) {
    Identifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  final variable = declarationOf(element);
  return variable is VariableElement && variable.isConst
      ? variable.computeConstantValue()?.toStringValue()
      : null;
}

/// The name of the translation file of the locale that [expression]
/// creates, such as `en` for `Locale('en')` and `en-US` for
/// `Locale('en', 'US')`, or `null` where it is not written so.
String? _localeNameOf(Expression? expression) {
  if (expression is! InstanceCreationExpression ||
      expression.constructorName.type.element?.name != 'Locale' ||
      expression.constructorName.name != null) {
    return null;
  }
  final codes = [
    for (final argument in expression.argumentList.arguments)
      if (argument is StringLiteral) argument.stringValue,
  ];
  if (codes.isEmpty ||
      codes.length != expression.argumentList.arguments.length ||
      codes.contains(null)) {
    return null;
  }
  return codes.join('-');
}
