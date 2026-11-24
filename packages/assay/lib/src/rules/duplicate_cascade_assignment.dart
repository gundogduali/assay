import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/repeatable.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports each section of a cascade that sets a property to the value an
/// earlier section of the same cascade set it to, with nothing but other
/// assignments between them: `..width = 1 ..height = 2 ..width = 1`.
///
/// The two sections are the same code, as `no_equal_branches` compares
/// branches, both are plain assignments with `=`, and the value assigned is
/// repeatable: a literal, a constant, a local variable, a parameter or a
/// `final` field. A value that a call, an index operator or a getter written
/// in the source gives can be another one the second time, and a method
/// section between the two can change what the property holds, as
/// `..reset()` does; neither is reported. A section that calls a method is
/// never reported, since `..pop()..pop()` does what it says twice.
///
/// A violation covers the section that repeats. Its fix deletes that
/// section, where the property is a field whose setter does nothing but
/// store the value.
final class DuplicateCascadeAssignment extends Rule {
  /// Creates the rule.
  const DuplicateCascadeAssignment();

  @override
  String get name => 'duplicate_cascade_assignment';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This section sets the property to the value an earlier section of the '
      'same cascade already set it to.';

  @override
  String get howToFix =>
      'Delete the repeated section, or set the property that was meant.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the repeated section',
    write: _deleteSection,
    isAvailableAt: _isFieldSection,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final sections = <Expression>[];
    unit.unit.accept(_RepeatedSectionCollector(sections));
    return [for (final section in sections) violationAt(unit, section)];
  }
}

/// Collects each cascade section that repeats an earlier assignment.
final class _RepeatedSectionCollector extends RecursiveAstVisitor<void> {
  _RepeatedSectionCollector(this._sections);

  final List<Expression> _sections;

  @override
  void visitCascadeExpression(CascadeExpression node) {
    final sections = node.cascadeSections;
    for (var later = 1; later < sections.length; later++) {
      if (_repeatsEarlier(sections, later)) _sections.add(sections[later]);
    }
    super.visitCascadeExpression(node);
  }

  /// Whether the section at [later] of [sections] repeats the last
  /// assignment before it to the same property, with only assignments
  /// between the two.
  static bool _repeatsEarlier(List<Expression> sections, int later) {
    final section = _assignmentOf(sections[later]);
    if (section == null ||
        section.leftHandSide is! PropertyAccess ||
        !isRepeatable(section.rightHandSide)) {
      return false;
    }
    for (var earlier = later - 1; earlier >= 0; earlier--) {
      final candidate = _assignmentOf(sections[earlier]);
      if (candidate == null) return false;
      if (sameCode(candidate.leftHandSide, section.leftHandSide)) {
        return sameCode(candidate, section);
      }
    }
    return false;
  }

  /// [section] when it is a plain assignment with `=`, or `null`.
  static AssignmentExpression? _assignmentOf(Expression section) =>
      section is AssignmentExpression && section.operator.type == TokenType.EQ
      ? section
      : null;
}

/// The repeated section of the violation at [site], or `null` where there
/// is none.
AssignmentExpression? _sectionAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  return node is AssignmentExpression && node.parent is CascadeExpression
      ? node
      : null;
}

/// Whether the section at [site] sets a field, whose setter only stores the
/// value, so that deleting the second assignment changes nothing.
bool _isFieldSection(FixSite site) {
  final setter = _sectionAt(site)?.writeElement;
  return setter is SetterElement && setter.isOriginVariable;
}

void _deleteSection(FixSite site, DartFileEditBuilder builder) {
  final section = _sectionAt(site);
  final before = section?.beginToken.previous;
  if (section == null || before == null) return;
  builder.addDeletion(SourceRange(before.end, section.end - before.end));
}
