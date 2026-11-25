import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';

/// Reports a `cast` of a collection or a stream to the type arguments it
/// has already: `names.cast<String>()` on a `List<String>`. The cast
/// wraps it in a view that checks each element against a type all of
/// them have, and gives back the same static type.
///
/// The type arguments must be the same exactly. `names.cast<Object>()`
/// is not reported, though it cannot fail either: without it the value
/// would have another static type, which may be why it is there. Only the
/// `cast` of a value whose static type is a class of `dart:core`,
/// `dart:collection` or `dart:async` is judged: without the cast, a value
/// of a class of the code's own would keep the type of that class. A cast of one value, `name as String`, is the
/// analyzer's own warning `unnecessary_cast`.
///
/// A violation covers the name `cast`. Its fix deletes the call, where no
/// comment stands in it: the value keeps its static type and loses only
/// the wrapper.
final class CastToOwnType extends Rule {
  /// Creates the rule.
  const CastToOwnType();

  @override
  String get name => 'cast_to_own_type';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This value already has these type arguments, so the cast only wraps '
      'it in a view that checks every element for nothing.';

  @override
  String get howToFix => 'Delete the call of `cast`.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the cast',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <SimpleIdentifier>[];
    unit.unit.accept(_OwnTypeCasts(names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each `cast` to the type arguments the value has.
final class _OwnTypeCasts extends RecursiveAstVisitor<void> {
  _OwnTypeCasts(this._names);

  final List<SimpleIdentifier> _names;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_isToOwnType(node)) _names.add(node.methodName);
    super.visitMethodInvocation(node);
  }
}

/// The libraries whose classes' `cast` the rule judges.
const _judgedLibraries = {'dart:core', 'dart:collection', 'dart:async'};

/// Whether [node] is a `cast` of the SDK's collections to the type
/// arguments its target has.
bool _isToOwnType(MethodInvocation node) {
  final method = node.methodName.element;
  final declaring = method?.enclosingElement;
  final target = node.realTarget?.staticType;
  final types = node.typeArgumentTypes;
  if (node.methodName.name != 'cast' ||
      node.argumentList.arguments.isNotEmpty ||
      method is! MethodElement ||
      declaring is! InterfaceElement ||
      target is! InterfaceType ||
      !_isOfJudgedLibrary(declaring) ||
      !_isOfJudgedLibrary(target.element) ||
      types == null) {
    return false;
  }
  final own = target.asInstanceOf(declaring)?.typeArguments;
  return own != null && _areSame(own, types);
}

/// Whether [element] is declared in one of the libraries the rule judges.
bool _isOfJudgedLibrary(Element element) =>
    _judgedLibraries.contains(element.library?.uri.toString());

/// Whether [first] and [second] hold the same types in the same order.
bool _areSame(List<DartType> first, List<DartType> second) {
  if (first.length != second.length) return false;
  for (var index = 0; index < first.length; index++) {
    if (first[index] != second[index]) return false;
  }
  return true;
}

/// The call of the violation at [site], or `null` where there is none to
/// delete.
MethodInvocation? _castAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final call = node?.parent;
  return node is SimpleIdentifier &&
          node.offset == site.offset &&
          call is MethodInvocation &&
          call.methodName == node &&
          call.target != null &&
          _isToOwnType(call) &&
          !hasCommentBetween(
            call.operator ?? call.methodName.token,
            call.endToken,
          )
      ? call
      : null;
}

bool _isDeletable(FixSite site) => _castAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  final call = _castAt(site);
  final target = call?.target;
  if (call == null || target == null) return;
  builder.addDeletion(SourceRange(target.end, call.end - target.end));
}
