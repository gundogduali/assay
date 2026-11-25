import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/local_flow.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports a local variable that is given the value of an earlier one of
/// the same block, by the same code, when nothing between the two could
/// change that value: `final h = size.width;` after `final w =
/// size.width;`, where `size.height` was likely meant, or the same value
/// is held twice under two names.
///
/// The value must be repeatable, so that the second evaluation gives what
/// the first gave: locals, parameters, final fields, constants and the
/// members of the core library that only read, such as `length`, joined
/// by the operators of the core library. A getter written in the source,
/// an index operator and a call may give another value each time, and are
/// not judged. The value must read a variable: two counters that start at
/// `0` are not alike, and neither are two copies of one name.
///
/// Nothing between may change it: neither variable, nor a local or a
/// parameter the value reads, is assigned anywhere in the function; and
/// where the value reads a member of the core library, which a call can
/// change (`list.length`), only declarations with repeatable values stand
/// between the two. A `late` variable, whose value is computed when it is
/// first read, is not judged.
///
/// A violation covers the name of the later variable and names the
/// earlier one.
final class DuplicateLocalValue extends Rule {
  /// Creates the rule.
  const DuplicateLocalValue();

  @override
  String get name => 'duplicate_local_value';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This variable is given the same value as an earlier one, by the same '
      'code, and nothing between them changes it.';

  @override
  String get howToFix =>
      'Use the earlier variable, or write the value that was meant here.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final pairs = <(VariableDeclaration, VariableDeclaration)>[];
    unit.unit.accept(_Twins(pairs));
    return [
      for (final (earlier, later) in pairs)
        _naming(violationAt(unit, later.name), earlier.name.lexeme),
    ];
  }

  /// [general] with a message that names the variable [earlier].
  Violation _naming(Violation general, String earlier) => Violation(
    rule: general.rule,
    file: general.file,
    range: general.range,
    message:
        "This variable is given the same value as '$earlier', by the same "
        'code, and nothing between them changes it.',
    howToFix: "Use '$earlier', or write the value that was meant here.",
  );
}

/// Collects each local variable that takes the value of an earlier one of
/// its block, with the earlier one.
final class _Twins extends RecursiveAstVisitor<void> {
  _Twins(this._pairs);

  final List<(VariableDeclaration, VariableDeclaration)> _pairs;

  @override
  void visitBlock(Block node) {
    final body = enclosingBodyOf(node);
    if (body != null) _collectIn(node, body);
    super.visitBlock(node);
  }

  void _collectIn(Block block, FunctionBody body) {
    final declared = <(VariableDeclaration, int)>[];
    final statements = block.statements;
    for (var index = 0; index < statements.length; index++) {
      for (final later in _judgedIn(statements[index])) {
        final earlier = declared
            .where((pair) => _areTwins(pair, (later, index), statements))
            .firstOrNull;
        if (earlier != null &&
            _holdsItsValue(earlier.$1, body) &&
            _holdsItsValue(later, body)) {
          _pairs.add((earlier.$1, later));
        }
        declared.add((later, index));
      }
    }
  }
}

/// The variables that [statement] declares with a value that may be
/// judged: not `late`, repeatable and reading a variable.
Iterable<VariableDeclaration> _judgedIn(Statement statement) {
  if (statement is! VariableDeclarationStatement) return const [];
  final list = statement.variables;
  if (list.isLate) return const [];
  return list.variables.where((variable) {
    final value = variable.initializer?.unParenthesized;
    return value != null &&
        value is! SimpleIdentifier &&
        isRepeatable(value) &&
        _readsVariable(value);
  });
}

/// Whether [later], declared by the statement at its index, takes the value
/// of [earlier], declared at its own index, in [statements].
bool _areTwins(
  (VariableDeclaration, int) earlier,
  (VariableDeclaration, int) later,
  List<Statement> statements,
) {
  final (first, firstIndex) = earlier;
  final (second, secondIndex) = later;
  final value = first.initializer;
  final again = second.initializer;
  if (value == null || again == null || !sameCode(value, again)) {
    return false;
  }
  if (!_readsCoreMember(value) || secondIndex <= firstIndex) return true;
  return statements
      .sublist(firstIndex + 1, secondIndex)
      .every(_isQuietDeclaration);
}

/// Whether [variable], and every local the value of it reads, keeps its
/// value in [body]: none of them is assigned there.
bool _holdsItsValue(VariableDeclaration variable, FunctionBody body) {
  final written = localsWrittenIn(body);
  final own = variable.declaredFragment?.element;
  final value = variable.initializer;
  return !written.contains(own) &&
      value != null &&
      localsMentionedIn(value).every((local) => !written.contains(local));
}

/// Whether [statement] only declares variables with repeatable values, or
/// with none.
bool _isQuietDeclaration(Statement statement) =>
    statement is VariableDeclarationStatement &&
    statement.variables.variables.every(
      (variable) => switch (variable.initializer) {
        null => true,
        final value => isRepeatable(value),
      },
    );

/// Whether [value] reads a variable: a local, a parameter, or a field or a
/// top-level variable that is not constant.
bool _readsVariable(Expression value) {
  final finder = _NameFinder(
    (element) => switch (element) {
      LocalVariableElement(:final isConst) => !isConst,
      FormalParameterElement() => true,
      GetterElement(:final variable, :final isOriginVariable) =>
        isOriginVariable && !variable.isConst,
      _ => false,
    },
  );
  value.accept(finder);
  return finder.found;
}

/// Whether [value] reads a member of the core library that is no field,
/// such as `length`, whose answer a call can change.
bool _readsCoreMember(Expression value) {
  final finder = _NameFinder(
    (element) => element is GetterElement && !element.isOriginVariable,
  );
  value.accept(finder);
  return finder.found;
}

/// Finds a name whose element [_accepts] takes.
final class _NameFinder extends RecursiveAstVisitor<void> {
  _NameFinder(this._accepts);

  final bool Function(Element element) _accepts;

  bool found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element;
    if (element != null && _accepts(element)) found = true;
  }
}
