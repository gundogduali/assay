import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a collection of the Dart libraries made with its `from`
/// constructor out of elements that already have the type it holds:
/// `List<int>.from(ints)`, where `List<int>.of(ints)` says the same.
///
/// `from` takes elements of any type and casts each one as it copies it,
/// so a wrong element type shows only when the program runs; `of` takes
/// elements of the type the collection holds, which the compiler checks.
/// Where the elements have that type already, nothing can fail the cast,
/// and `of` copies the same elements into a collection of the same type
/// without casting any.
///
/// Reported only where the two give a collection of the same type: the
/// type arguments are written and the element type of the source is a
/// subtype of them, or they are inferred and are exactly the element type
/// of the source. A source of type `dynamic` or with `dynamic` elements,
/// which only `from` casts as the program runs, is not reported, nor is
/// a collection whose inferred type arguments are not those of the
/// elements: `final copy = List.from(ints)` is a `List<dynamic>`, which
/// `List.of(ints)` would make a `List<int>`. Only a class of a Dart
/// library that has both
/// constructors, taking the same arguments after the first, counts: the
/// `List`, `Set` and `Map` of `dart:core` and the collections of
/// `dart:collection`.
///
/// A violation covers the constructor name. Its fix writes `of` in place
/// of `from`.
final class TypedSourceCopiedWithFrom extends Rule {
  /// Creates the rule.
  const TypedSourceCopiedWithFrom();

  @override
  String get name => 'typed_source_copied_with_from';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'These elements already have the type the collection holds, so from '
      'only casts each of them again.';

  @override
  String get howToFix =>
      "Make the collection with 'of', which takes the elements as they are "
      'typed.';

  @override
  RuleFix get fix => const RuleFix(description: "Use 'of'", write: _rewrite);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final copies = <ConstructorName>[];
    unit.unit.accept(_TypedCopies(copies, unit.typeSystem));
    return [for (final name in copies) violationAt(unit, name)];
  }
}

/// Collects the constructor name of each copy made with `from` that `of`
/// can make.
final class _TypedCopies extends RecursiveAstVisitor<void> {
  _TypedCopies(this._names, this._types);

  final List<ConstructorName> _names;
  final TypeSystem _types;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_isTypedCopy(node, _types)) _names.add(node.constructorName);
    super.visitInstanceCreationExpression(node);
  }
}

/// Whether [node] is a `from` of a collection of a Dart library whose
/// source already has the type the collection holds.
bool _isTypedCopy(InstanceCreationExpression node, TypeSystem types) {
  final from = node.constructorName.element;
  final made = node.staticType;
  final arguments = node.argumentList.arguments;
  if (from == null ||
      from.name != 'from' ||
      made is! InterfaceType ||
      arguments.isEmpty ||
      arguments.first is NamedArgument ||
      !_hasOfLike(from)) {
    return false;
  }
  final source = arguments.first.argumentExpression.staticType;
  final given = _elementTypesOf(source, isMap: _isMap(made));
  return given != null &&
      _holds(
        made.typeArguments,
        given,
        types,
        written: node.constructorName.type.typeArguments != null,
      );
}

/// Whether a collection whose type arguments are [held] holds elements of
/// the types [given] as they are: each is a subtype of its type argument
/// where the type arguments are [written], and is that type argument
/// where they are inferred; a `dynamic` one never.
bool _holds(
  List<DartType> held,
  List<DartType> given,
  TypeSystem types, {
  required bool written,
}) {
  if (given.length != held.length) return false;
  for (var index = 0; index < held.length; index++) {
    final element = given[index];
    final fits = written
        ? types.isSubtypeOf(element, held[index])
        : element == held[index];
    if (element is DynamicType || !fits) return false;
  }
  return true;
}

/// Whether [from], a constructor named `from` of a class of a Dart
/// library, has a sibling named `of` that takes the same arguments after
/// the first.
bool _hasOfLike(ConstructorElement from) {
  final owner = from.enclosingElement;
  if (!owner.library.uri.isScheme('dart')) return false;
  final of = owner.getNamedConstructor('of');
  if (of == null) return false;
  final rest = from.formalParameters.skip(1).toList();
  final ofRest = of.formalParameters.skip(1).toList();
  if (rest.length != ofRest.length) return false;
  for (var index = 0; index < rest.length; index++) {
    final one = rest[index];
    final other = ofRest[index];
    if (one.isNamed != other.isNamed ||
        one.isOptional != other.isOptional ||
        (one.isNamed && one.name != other.name)) {
      return false;
    }
  }
  return true;
}

/// Whether [type] is the `Map` of `dart:core` or implements it.
bool _isMap(InterfaceType type) =>
    type.isDartCoreMap ||
    type.allSupertypes.any((supertype) => supertype.isDartCoreMap);

/// The types of the elements of a source of static type [source]: its
/// key and value types where [isMap], its element type otherwise; `null`
/// where it has none.
List<DartType>? _elementTypesOf(DartType? source, {required bool isMap}) {
  if (source is! InterfaceType) return null;
  for (final type in [source, ...source.allSupertypes]) {
    if (isMap ? type.isDartCoreMap : type.isDartCoreIterable) {
      return type.typeArguments;
    }
  }
  return null;
}

void _rewrite(FixSite site, DartFileEditBuilder builder) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final name = node?.thisOrAncestorOfType<ConstructorName>()?.name;
  if (name != null && name.name == 'from') {
    builder.addSimpleReplacement(name.sourceRange, 'of');
  }
}
