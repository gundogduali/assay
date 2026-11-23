import 'package:analyzer/dart/element/element.dart';

/// The key by which the cross-file checks know a declaration in every file
/// of a project, and the key of the type or extension it is a member of.
typedef ElementKey = ({String key, String? container});

/// The key of [element] as the cross-file checks know it: the same for
/// the declaration and for every reference to it, in whichever file and
/// analysis context either is.
///
/// A key is made of the path of the library's defining file and the name,
/// with the name of the type or extension in front for a member: path and
/// name are the same in every analysis context, where the element objects
/// are not. A getter and a setter are known by the variable they belong
/// to, so a field, its getter and its setter share one key, and so do an
/// explicit getter and setter of one name; an initializing formal
/// parameter is known by its field. An extension without a name is known
/// by where it starts.
///
/// `null` for an element that is not a declaration of a library or a
/// member of one: a local variable or function, a parameter, a type
/// parameter, an import prefix; and for every element of a `dart:`
/// library.
ElementKey? keyOf(Element? element) {
  final declared = declarationOf(element);
  final library = declared?.library;
  if (declared == null || library == null || library.uri.isScheme('dart')) {
    return null;
  }
  final path = library.firstFragment.source.fullName;
  return switch (declared.enclosingElement) {
    LibraryElement() => (key: '$path#${_nameOf(declared)}', container: null),
    final InstanceElement container => (
      key: '$path#${_nameOf(container)}.${_nameOf(declared)}',
      container: '$path#${_nameOf(container)}',
    ),
    _ => null,
  };
}

/// The path of the defining file of the library that declares [element],
/// or `null` for an element of no library.
String? libraryPathOf(Element element) =>
    element.library?.firstFragment.source.fullName;

/// The element that declares what [element] names: the declaration behind
/// a substituted member, the variable behind a getter or a setter, the
/// field behind an initializing formal parameter.
Element? declarationOf(Element? element) => switch (element?.baseElement) {
  PropertyAccessorElement(:final variable) => variable.baseElement,
  FieldFormalParameterElement(:final field?) => field.baseElement,
  final other => other,
};

String _nameOf(Element element) =>
    element.name ?? 'extension@${element.firstFragment.offset}';
