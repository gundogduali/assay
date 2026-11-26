/// What the rules of security ask about a declaration they know by name:
/// whether it is one of the library of the SDK or of the package that
/// declares it, and which class declares a member.
///
/// A package is known by the start of its name, so that a class that a
/// package of a plugin declares in its platform interface, and the package
/// of the plugin exports, is still known: `webview_flutter` stands for that
/// package and for `webview_flutter_platform_interface`. No library path
/// is ever compared, since a package may move a declaration from one of
/// its files to another.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';

/// The scheme of the address of a library of the SDK.
const _sdkScheme = 'dart';

/// The scheme of the address of a library of a package.
const _packageScheme = 'package';

/// Whether [element] is declared in a package whose name is [prefix], or
/// starts with [prefix] and an underscore: in `http`, `http_parser` is
/// another package that `http` stands for as well.
bool isFromPackage(Element? element, String prefix) {
  final address = element?.library?.uri;
  if (address == null || !address.isScheme(_packageScheme)) return false;
  final package = address.pathSegments.firstOrNull ?? '';
  return package == prefix || package.startsWith('${prefix}_');
}

/// A class, a mixin or an enum that a rule knows by its name and by where
/// it is declared: a library of the SDK, such as `dart:io`, or a package by
/// the start of its name, as [isFromPackage] reads it.
final class KnownClass {
  /// Creates the class named [name] of [declaredIn], which is either the
  /// address of a library of the SDK, `dart:io`, or the name a package
  /// starts with, `http`.
  const KnownClass(this.declaredIn, this.name);

  /// Where the class is declared: the address of a library of the SDK, or
  /// the name that the name of the package that declares it starts with.
  final String declaredIn;

  /// The name of the class.
  final String name;

  /// Whether [element] is declared where this class is, whatever its name.
  bool isDeclaredWithIt(Element? element) {
    if (!declaredIn.startsWith('$_sdkScheme:')) {
      return isFromPackage(element, declaredIn);
    }
    final address = element?.library?.uri;
    if (address == null || !address.isScheme(_sdkScheme)) return false;
    final library = '$_sdkScheme:${address.path}';
    return library == declaredIn || _exportedBy[library] == declaredIn;
  }

  /// The libraries of the SDK whose declarations a public library of it
  /// exports as its own, by the address of each: `dart:io` exports the
  /// client and the server of HTTP and the web socket of `dart:_http`.
  static const _exportedBy = {'dart:_http': 'dart:io'};

  /// Whether [element] is this class itself.
  bool isIt(Element? element) =>
      element is InterfaceElement &&
      element.name == name &&
      isDeclaredWithIt(element);

  /// Whether [element] is this class or has it among its supertypes.
  bool isOrIsBelow(Element? element) =>
      element is InterfaceElement &&
      (isIt(element) ||
          element.allSupertypes.any((supertype) => isIt(supertype.element)));

  /// Whether [element] is a method, a getter, a setter or a constructor
  /// named one of [names] that this class declares, or a class below it
  /// that is declared where this class is: never an override that a
  /// project writes.
  bool hasMember(Element? element, Set<String> names) {
    final member = element?.baseElement;
    if (member is! ExecutableElement) return false;
    final name = member is SetterElement
        ? member.variable.name
        : member.name ?? '';
    return names.contains(name) &&
        isDeclaredWithIt(member) &&
        isOrIsBelow(member.enclosingElement);
  }

  /// Whether [creation] makes an object of this class with one of the
  /// constructors named [constructors]: `new` for the unnamed one.
  bool isMadeBy(InstanceCreationExpression creation, Set<String> constructors) {
    final constructor = creation.constructorName.element?.baseElement;
    return constructor != null &&
        isIt(constructor.enclosingElement) &&
        constructors.contains(_nameOf(constructor));
  }

  /// The name of [constructor], `new` for the unnamed one.
  static String _nameOf(Element constructor) => switch (constructor.name) {
    null || '' => 'new',
    final name => name,
  };
}

/// Whether [element] is the function named one of [names] at the top level
/// of a package that [isFromPackage] accepts for [prefix].
bool isTopLevelFunctionOf(Element? element, String prefix, Set<String> names) =>
    element is TopLevelFunctionElement &&
    names.contains(element.name) &&
    isFromPackage(element, prefix);

/// The argument of [arguments] named [name], without its label, or `null`
/// where it has none of that name.
Expression? namedArgument(ArgumentList arguments, String name) {
  for (final argument in arguments.arguments) {
    if (argument is NamedArgument && argument.name.lexeme == name) {
      return argument.argumentExpression;
    }
  }
  return null;
}

/// The positional argument of [arguments] at [index], or `null` where it
/// has fewer.
Expression? positionalArgument(ArgumentList arguments, int index) {
  final positional = [
    for (final argument in arguments.arguments)
      if (argument is! NamedArgument) argument.argumentExpression,
  ];
  return index < positional.length ? positional[index] : null;
}
