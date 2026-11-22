/// What the rules of Flutter scope ask about the Flutter framework: whether
/// an element or a type is one of its declarations.
///
/// A declaration is of the Flutter framework when its library is one of the
/// package `flutter`. A unit that uses nothing of that package therefore
/// holds nothing these functions accept, and a rule that reports only what
/// they accept is silent in a package that does not use Flutter.
library;

import 'package:analyzer/dart/element/element.dart';

/// The name of the package that holds the Flutter framework.
const _flutterPackage = 'flutter';

/// Whether [element] is declared in the Flutter framework.
bool isDeclaredInFlutter(Element? element) {
  final uri = element?.library?.uri;
  return uri != null &&
      uri.isScheme('package') &&
      uri.pathSegments.firstOrNull == _flutterPackage;
}

/// Whether [element] is the member named [named] that the class of the
/// Flutter framework named [of] declares: a method, a getter or a setter.
/// An override of that member in another class is not the member itself.
bool isFlutterMember(
  Element? element, {
  required String of,
  required String named,
}) {
  final declared = element?.baseElement;
  return declared is ExecutableElement &&
      declared.name == named &&
      declared.enclosingElement?.name == of &&
      isDeclaredInFlutter(declared);
}

/// Whether [element] is the class of the Flutter framework named [name], or
/// has it among its supertypes.
bool isOrExtendsFlutterClass(InterfaceElement element, String name) =>
    _isFlutterClass(element, name) ||
    element.allSupertypes.any(
      (supertype) => _isFlutterClass(supertype.element, name),
    );

bool _isFlutterClass(InterfaceElement element, String name) =>
    element.name == name && isDeclaredInFlutter(element);
