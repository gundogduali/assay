import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/filtered_collections.dart';
import 'package:assay/src/rules/test_side.dart';

/// Reports `first`, `last`, `single` or `reduce` of what a filter kept,
/// where nothing around shows that it kept anything:
/// `items.where((item) => item.id == id).first`. Each of them throws a
/// `StateError` when the filter kept no element, `single` also when it
/// kept more than one.
///
/// The filters are `where`, `whereType`, `skipWhile`, `takeWhile` and
/// `nonNulls` of the SDK. The read is judged on the filter's result
/// itself, and on what `map`, `cast`, `toList`, `toSet`, `reversed` or
/// `followedBy` make of it, or a local variable declared with one of them
/// and not assigned again.
///
/// Not reported where a test of that code for its length or emptiness
/// stands around the read: in the condition of an `if` (its `when` clause
/// too), a conditional, a `while`, `&&` or `||` around it, in an `if` or
/// an `assert` before it in a block around it, or as the collection that a
/// `for` around it goes over; nor after an `add` or `insert` to it before
/// the read. A test of the collection that was filtered says nothing of
/// what the filter kept. Nothing on the test side of a project is judged,
/// where an empty collection fails the test that reads it.
///
/// A collection that is not filtered is not judged: whether it holds an
/// element is most often known from how it was made, which the code around
/// the read does not show.
///
/// A violation covers the name of the member.
final class ElementReadFromFilter extends Rule {
  /// Creates the rule.
  const ElementReadFromFilter();

  @override
  String get name => 'element_read_from_filter';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This reads an element of what a filter kept, and nothing here shows '
      'that it kept one: when it kept none, the read throws.';

  @override
  String get howToFix =>
      "Use 'firstOrNull', 'lastOrNull' or 'singleOrNull' and handle null, "
      "give 'firstWhere' an 'orElse', or test 'isNotEmpty' first.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide(unit.unit.declaredFragment).holds(unit.libraryElement)) {
      return const [];
    }
    final names = <SimpleIdentifier>[];
    unit.unit.accept(_UnprovenReads(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// The members that read one element and throw where there is none.
const _elementReads = {'first', 'last', 'single', 'reduce'};

/// Collects the name of each element read of a filtered collection not
/// shown to hold an element.
final class _UnprovenReads extends RecursiveAstVisitor<void> {
  _UnprovenReads(this._names);

  final List<SimpleIdentifier> _names;

  @override
  void visitPropertyAccess(PropertyAccess node) {
    final target = node.target;
    if (target != null && !node.isNullAware) {
      _judge(target, node.propertyName);
    }
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    _judge(node.prefix, node.identifier);
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.realTarget;
    if (target != null && !node.isNullAware) {
      _judge(target, node.methodName);
    }
    super.visitMethodInvocation(node);
  }

  void _judge(Expression collection, SimpleIdentifier member) {
    if (!_elementReads.contains(member.name) ||
        !_isCoreCollectionMember(member.element)) {
      return;
    }
    final chain = filteredChainOf(collection);
    if (chain.isNotEmpty && !isShownNonEmpty(chain, at: member)) {
      _names.add(member);
    }
  }
}

/// Whether [element] is a member of a collection class of the core
/// library or of `dart:collection`.
bool _isCoreCollectionMember(Element? element) {
  if (element is! ExecutableElement || element.isStatic) return false;
  final library = element.library;
  return library.isDartCore || library.uri.toString() == 'dart:collection';
}
