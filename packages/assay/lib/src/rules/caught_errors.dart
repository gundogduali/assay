/// Whether a `try` around a call catches what the call throws, for the
/// rules that report a call that throws where nothing catches it.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/type.dart';

/// Whether [node] stands in the body of a `try` of the function that holds
/// it, one of whose `catch` clauses catches an error of the classes of
/// `dart:core` that [caught] names.
///
/// A clause without `on`, and one `on Object` or `on dynamic`, catches
/// everything; a clause `on` one of the classes of [caught] catches that
/// class. A `try` around the function that holds [node], also around a
/// function literal that holds it, is not asked: the function may run when
/// that `try` has long ended.
bool isCaughtAround(AstNode node, Set<String> caught) {
  var child = node;
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    if (parent is FunctionBody) return false;
    if (parent is TryStatement &&
        parent.body == child &&
        parent.catchClauses.any((clause) => _catches(clause, caught))) {
      return true;
    }
    child = parent;
  }
  return false;
}

/// Whether [clause] catches everything, or one of the classes of
/// `dart:core` that [caught] names.
bool _catches(CatchClause clause, Set<String> caught) {
  final written = clause.exceptionType;
  if (written == null) return true;
  final type = written.type;
  if (type is DynamicType) return true;
  return type is InterfaceType &&
      type.element.library.isDartCore &&
      (type.isDartCoreObject || caught.contains(type.element.name));
}
