import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/security_class.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/credential_names.dart';
import 'package:assay/src/rules/debug_only.dart';
import 'package:assay/src/rules/in_function_flow.dart';
import 'package:assay/src/rules/package_members.dart';
import 'package:assay/src/rules/secret_bindings.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/variable_values.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// Reports a generator of random numbers of `dart:math` made by `Random()`
/// or `Random(seed)` whose values make a secret: whoever sees a few of its
/// values, or knows when it was made, can tell the next ones.
///
/// A value of it is one that `nextInt`, `nextDouble` or `nextBool` draws
/// from a generator made in place, or held by a local variable, a final
/// field or a final variable at the top level of the file that one of
/// those makes. It makes a secret where, inside the function that draws
/// it, it reaches what the function returns and the function is named for
/// one (`generateToken`, `_randomPassword`, `createNonce`:
/// [secretValueKindOf]), or where it reaches a value bound to such a name,
/// as the initializer of a variable, the right side of an assignment, a
/// named argument or the value of a map entry: by the in-function flow of
/// [InFunctionFlow]; through the calls of the SDK that make a text of it
/// ([sdkCallParts]: picking letters by index, `List.generate`,
/// `String.fromCharCodes`, `join`); and into a local variable that the
/// function writes it into, by an assignment (`token += …`) or a method
/// of the SDK called on the variable (`buffer.write(…)`, `letters.add(…)`).
/// A variable at the top level or a field makes a secret where its own
/// name names one.
///
/// Silent for `Random.secure()`; for a value that makes no secret, such as
/// a colour, a delay, a shuffle or the key of a widget, the delay of a
/// retry in a function named for a secret among them, which it does not
/// return (`refreshToken()`); for a name whose last word is no secret
/// (`tokenCount`, `passwordLength`); for a generator handed in, whose
/// making is not seen; in debug-only code; and on the test side.
///
/// One violation for each function: it covers the making of the generator
/// where the function makes it, and the first value drawn otherwise. Its
/// fix writes `Random.secure()` for a `Random()` without a seed: the same
/// type, and nothing can rely on the values of a generator without a seed.
final class WeakRandomForSecret extends Rule {
  /// Creates the rule.
  const WeakRandomForSecret();

  @override
  String get name => 'weak_random_for_secret';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  SecurityClass get security => _security;

  /// The security class of the rule.
  static const _security = SecurityClass([338], MobileRisk.m10, 5.9);

  @override
  String get message =>
      'Random() of dart:math is predictable, and this value has to stay '
      'secret.';

  @override
  String get howToFix => 'Use Random.secure().';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Use Random.secure()',
    write: _secure,
    isAvailableAt: _isUnseeded,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final draws = _Draws(unit.unit);
    unit.unit.accept(draws);
    final violations = <Violation>[];
    for (final MapEntry(key: scope, value: drawn) in draws.byScope.entries) {
      final kind = _secretMadeIn(scope, drawn);
      if (kind == null) continue;
      violations.add(
        saying(
          violationAt(unit, _placeOf(scope, drawn.first, unit.unit)),
          message:
              'Random() of dart:math is predictable, and this value is '
              '$kind.',
          howToFix: howToFix,
        ),
      );
    }
    return violations;
  }
}

const _random = KnownClass('dart:math', 'Random');
const _draws = {'nextInt', 'nextDouble', 'nextBool'};
const _new = {'new'};

/// The making of a generator by `Random()` or `Random(seed)` that [source]
/// is, or that a local variable, a final field or a final variable at the
/// top level of [unit] that it reads is given; `null` for any other.
InstanceCreationExpression? _weakMakingOf(
  Expression? source,
  CompilationUnit unit,
) {
  final plain = source?.unParenthesized;
  final made = switch (plain) {
    final InstanceCreationExpression creation => creation,
    null => null,
    _ => initialValueOf(plain, unit, finalOfFile: true)?.unParenthesized,
  };
  return made is InstanceCreationExpression && _random.isMadeBy(made, _new)
      ? made
      : null;
}

/// The function that [node] is in, or the field or the variable at the
/// top level that it initializes: what a secret is made in.
AstNode _scopeOf(AstNode node) {
  for (var place = node.parent; place != null; place = place.parent) {
    if (place is FunctionDeclaration ||
        place is MethodDeclaration ||
        place is ConstructorDeclaration ||
        _isOfFieldOrTopLevel(place)) {
      return place;
    }
  }
  return node.root;
}

/// Whether [node] declares a field or a variable at the top level.
bool _isOfFieldOrTopLevel(AstNode node) =>
    node is VariableDeclaration &&
    switch (node.parent?.parent) {
      FieldDeclaration() || TopLevelVariableDeclaration() => true,
      _ => false,
    };

/// What secret the values [drawn] make in [scope], in words for a message,
/// or `null` where they make none.
String? _secretMadeIn(AstNode scope, List<MethodInvocation> drawn) {
  final flow = _flowOfDraws(scope, drawn);
  final named = switch (scope) {
    FunctionDeclaration(
      :final name,
      functionExpression: FunctionExpression(:final body),
    ) ||
    MethodDeclaration(
      :final name,
      :final body,
    ) when returnedBy(body).any(flow.reaches) => secretValueKindOf(name.lexeme),
    VariableDeclaration(:final name, :final initializer?)
        when flow.reaches(initializer) =>
      secretValueKindOf(name.lexeme),
    _ => null,
  };
  if (named != null) return named;
  for (final (:name, :value) in bindingsIn(scope)) {
    final kind = secretValueKindOf(name);
    if (kind != null && flow.reaches(value)) return kind;
  }
  return null;
}

/// The flow from the values [drawn] in [scope], by the in-function flow
/// and the calls of the SDK that make a text of them ([sdkCallParts]), in
/// which a read of a local variable that [scope] writes such a value into
/// is a value drawn as well.
InFunctionFlow _flowOfDraws(AstNode scope, List<MethodInvocation> drawn) {
  final writes = _Writes();
  scope.accept(writes);
  final holding = <Element>{};
  final flow = InFunctionFlow(
    (expression) =>
        drawn.contains(expression) ||
        holding.contains(variableReadBy(expression)?.baseElement),
    alsoThrough: sdkCallParts,
  );
  for (var grown = true; grown;) {
    grown = false;
    for (final MapEntry(key: variable, value: values) in writes.into.entries) {
      if (!holding.contains(variable) && values.any(flow.reaches)) {
        grown = holding.add(variable);
      }
    }
  }
  return flow;
}

/// Collects the values that code writes into each local variable: its
/// initializer, the right side of each assignment to it, a compound one
/// among them (`token += …`), and the arguments of each method of the SDK
/// called on it (`buffer.write(…)`, `letters.add(…)`).
final class _Writes extends RecursiveAstVisitor<void> {
  final Map<Element, List<Expression>> into = {};

  void _add(Element? variable, Iterable<Expression> values) {
    if (variable is LocalVariableElement) {
      into.putIfAbsent(variable.baseElement, () => []).addAll(values);
    }
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    _add(node.declaredFragment?.element, [?node.initializer]);
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    _add(node.writeElement, [node.rightHandSide]);
    super.visitAssignmentExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final target = node.realTarget;
    if (target != null &&
        (node.methodName.element?.library?.uri.isScheme('dart') ?? false)) {
      _add(variableReadBy(target), [
        for (final argument in node.argumentList.arguments)
          argument.argumentExpression,
      ]);
    }
    super.visitMethodInvocation(node);
  }
}

/// Where the violation of [scope], whose first value drawn is [first], is
/// placed: the making of the generator where [scope] holds it, else that
/// value.
AstNode _placeOf(AstNode scope, MethodInvocation first, CompilationUnit unit) {
  final making = _weakMakingOf(first.realTarget, unit);
  return making != null &&
          making.offset >= scope.offset &&
          making.end <= scope.end
      ? making
      : first;
}

/// Collects each value drawn from a generator made by `Random()` or
/// `Random(seed)`, outside of debug-only code, by the function or the
/// variable it is drawn in.
final class _Draws extends RecursiveAstVisitor<void> {
  _Draws(this._unit);

  final CompilationUnit _unit;

  final Map<AstNode, List<MethodInvocation>> byScope = {};

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_random.hasMember(node.methodName.element, _draws) &&
        _weakMakingOf(node.realTarget, _unit) != null &&
        !isInDebugOnlyCode(node)) {
      byScope.putIfAbsent(_scopeOf(node), () => []).add(node);
    }
    super.visitMethodInvocation(node);
  }
}

/// The making of a generator by `Random()` without a seed that the
/// violation at [site] covers, or `null` where it covers anything else.
InstanceCreationExpression? _unseededAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is InstanceCreationExpression &&
          node.offset == site.offset &&
          node.length == site.length &&
          _random.isMadeBy(node, _new) &&
          node.argumentList.arguments.isEmpty
      ? node
      : null;
}

bool _isUnseeded(FixSite site) => _unseededAt(site) != null;

void _secure(FixSite site, DartFileEditBuilder builder) {
  if (_unseededAt(site) case final making?) {
    builder.addSimpleInsertion(making.constructorName.type.end, '.secure');
  }
}
