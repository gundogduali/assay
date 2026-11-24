import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/closed_cases.dart';

/// Reports a `default` or a `_` case of a switch on an enum or on a sealed
/// type that stands in for only one or two values or subtypes, which the
/// other cases leave out.
///
/// A switch on such a type that names each value is checked by the
/// compiler: a value added later is an error until a case handles it. A
/// catch-all case turns that off, and the new value falls into it without
/// a word. Where the other cases already name all but one or two of the
/// values, the catch-all saves little and costs that check.
///
/// A catch-all is `default`, `_`, or a variable without a type that takes
/// any value. A value is named by a case that names it or its type, also
/// under a `when` clause or with a test of a field, so that the count is of
/// the values no case mentions; null counts as one more value of a nullable
/// type. The rule leaves alone:
///
/// - a catch-all that stands in for three values or more, which is a
///   switch that handles a few of many on purpose;
/// - the `default` of a switch statement on an enum, which the SDK lint
///   `no_default_cases` reports;
/// - a sealed type of which a subtype is generic or is not a class, where
///   which subtypes a value can have is harder to tell.
///
/// A violation covers `default` or the pattern of the catch-all case.
final class CatchAllCaseOnClosedType extends Rule {
  /// Creates the rule.
  const CatchAllCaseOnClosedType();

  @override
  String get name => 'catch_all_case_on_closed_type';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This catch-all case stands in for the last one or two values of a '
      'closed type, so a value added later falls into it and the compiler '
      'says nothing.';

  @override
  String get howToFix =>
      'Name the values or the subtypes it stands for in cases of their own, '
      'so that the switch must handle each new one.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final places = <SyntacticEntity>[];
    unit.unit.accept(_CatchAllCollector(places, unit));
    return [for (final place in places) violationAt(unit, place)];
  }
}

/// Collects the catch-all cases that stand in for one or two members of a
/// closed type.
final class _CatchAllCollector extends RecursiveAstVisitor<void> {
  _CatchAllCollector(this._places, this._unit);

  final List<SyntacticEntity> _places;
  final ResolvedUnit _unit;

  @override
  void visitSwitchStatement(SwitchStatement node) {
    final members = _membersOf(node.expression.staticType);
    if (members != null) {
      final isEnum = members.first is FieldElement;
      _judge(members, [
        for (final member in node.members)
          switch (member) {
            SwitchDefault() => isEnum ? null : _Case(catchAll: member.keyword),
            SwitchCase(:final expression) => _Case(constant: expression),
            SwitchPatternCase(:final guardedPattern) => _Case.guarded(
              guardedPattern,
            ),
          },
      ]);
    }
    super.visitSwitchStatement(node);
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    final members = _membersOf(node.expression.staticType);
    if (members != null) {
      _judge(members, [
        for (final switchCase in node.cases)
          _Case.guarded(switchCase.guardedPattern),
      ]);
    }
    super.visitSwitchExpression(node);
  }

  /// The members of the closed type [type], each a value of an enum or a
  /// class of a sealed type, and null where the type is nullable; `null`
  /// where [type] is not closed in a way the rule can tell.
  List<Object>? _membersOf(DartType? type) {
    if (type is! InterfaceType) return null;
    final members = closedMembersOf(type.element);
    if (members == null || members.isEmpty) return null;
    return [
      ...members,
      if (type.nullabilitySuffix != NullabilitySuffix.none) nullMember,
    ];
  }

  /// Reports the catch-all of [cases] where the other cases name all but
  /// one or two of [members].
  void _judge(List<Object> members, List<_Case?> cases) {
    final catchAll = cases.map((switchCase) => switchCase?.catchAll).nonNulls;
    if (catchAll.isEmpty) return;
    final left = {...members};
    for (final switchCase in cases) {
      if (switchCase == null || switchCase.catchAll != null) continue;
      left.removeAll(
        namedBy(
          _unit.typeSystem,
          left,
          pattern: switchCase.pattern,
          constant: switchCase.constant,
        ),
      );
    }
    if (left.isNotEmpty && left.length <= _mostStoodFor) {
      _places.add(catchAll.last);
    }
  }
}

/// The most members that a catch-all case reported stands in for.
const _mostStoodFor = 2;

/// One case of a switch as the rule sees it: a catch-all, or what it
/// matches.
final class _Case {
  _Case({this.catchAll, this.constant}) : pattern = null;

  /// The case of [guarded], which is a catch-all where it has no `when`
  /// clause.
  _Case.guarded(GuardedPattern guarded)
    : catchAll = guarded.whenClause == null && isCatchAll(guarded.pattern)
          ? guarded.pattern
          : null,
      constant = null,
      pattern = guarded.pattern;

  /// The token or the pattern of a catch-all case.
  final SyntacticEntity? catchAll;

  /// The expression of a case of a switch statement in the old form.
  final Expression? constant;

  /// The pattern of a case in the form of patterns.
  final DartPattern? pattern;
}
