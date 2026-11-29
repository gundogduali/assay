import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/init_state_assignments.dart';
import 'package:assay/src/rules/unassigned_late_variables.dart';

/// Reports each `late` variable that has no initializer.
///
/// A variable is a top-level variable, a field, static or not, or a local
/// variable. One declaration can declare several: each of them that has no
/// initializer is a violation of its own, and one that has an initializer is
/// none.
///
/// A field of a `State` of the Flutter framework, of the class itself or of
/// a subclass of it in the project, is not reported when the `initState` of
/// its class assigns it unconditionally: an assignment to the field is a
/// statement of its own directly in the body of a synchronous `initState`,
/// and no statement before it can return. Flutter calls `initState` once,
/// before anything else of the state runs. An assignment in a method that
/// `initState` calls does not count. The same holds for a field of a mixin
/// whose `on` clause names such a `State`, which the `initState` of the
/// mixin itself assigns.
///
/// With [allowFinal], a `late final` variable with no initializer is not
/// reported: it can be assigned only once.
///
/// Each violation covers the name of the variable. Where the variable is a
/// private field that nothing in any file of its library assigns, its
/// message says so: the first read of it throws. Where such a private
/// field or top-level variable is also read, `late_field_never_assigned`,
/// which blocks, takes the violation over where it judges the file.
final class AvoidLate extends Rule {
  /// Creates the rule.
  const AvoidLate();

  /// The rule parameter that allows a `late final` variable with no
  /// initializer.
  static const allowFinal = BoolRuleParameter(
    name: 'allow_final',
    defaultValue: false,
    description:
        'Whether a late final variable with no initializer is allowed.',
  );

  @override
  String get name => 'avoid_late';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      "This 'late' variable has no initializer: nothing checks before run "
      'time that it is assigned before it is read.';

  /// The message of a violation at a private field that nothing in its
  /// library assigns.
  static const unassignedMessage =
      "This 'late' field has no initializer and nothing in its library "
      'assigns it, so the first read of it throws.';

  @override
  String get howToFix =>
      'Give the variable its value where it is declared or in the '
      'constructor, or make it nullable and handle null where it is read.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([allowFinal]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    final privateFields = <Token>{};
    unit.unit.accept(
      _LateCollector(
        names,
        privateFields,
        allowFinal: parameters.valueOf(allowFinal),
      ),
    );
    final unassigned = privateFields.isEmpty
        ? const <Token, bool>{}
        : unassignedLateVariablesOf(unit);
    return [
      for (final name in names)
        if (privateFields.contains(name) && unassigned.containsKey(name))
          _unassigned(violationAt(unit, name))
        else
          violationAt(unit, name),
    ];
  }

  /// [general] with the message that says that nothing assigns the field.
  static Violation _unassigned(Violation general) => Violation(
    rule: general.rule,
    file: general.file,
    range: general.range,
    message: unassignedMessage,
    howToFix: general.howToFix,
  );
}

/// Collects the name of every `late` variable that has no initializer, in
/// source order, leaving out the fields of a `State`, or of a mixin on one,
/// that its `initState` assigns unconditionally.
final class _LateCollector extends RecursiveAstVisitor<void> {
  _LateCollector(this._names, this._privateFields, {required this.allowFinal});

  final List<Token> _names;

  /// The names among [_names] that are of private fields.
  final Set<Token> _privateFields;

  /// Whether a `late final` variable with no initializer is left out.
  final bool allowFinal;

  /// The fields of the class or the mixin being visited that its
  /// `initState` assigns unconditionally; empty outside of one.
  Set<FieldElement> _assignedInInitState = const {};

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    _assignedInInitState = fieldsAssignedInInitState(node);
    super.visitClassDeclaration(node);
    _assignedInInitState = const {};
  }

  @override
  void visitMixinDeclaration(MixinDeclaration node) {
    _assignedInInitState = fieldsAssignedInMixinInitState(node);
    super.visitMixinDeclaration(node);
    _assignedInInitState = const {};
  }

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    if (node.isLate && !(allowFinal && node.isFinal)) {
      for (final variable in node.variables) {
        if (variable.equals == null &&
            !_assignedInInitState.contains(
              variable.declaredFragment?.element,
            )) {
          _add(variable.name, isField: node.parent is FieldDeclaration);
        }
      }
    }
    super.visitVariableDeclarationList(node);
  }

  /// Adds [name], the name of a variable that is reported, and notes it
  /// among the private fields where [isField] and its name is private.
  void _add(Token name, {required bool isField}) {
    _names.add(name);
    if (isField && name.lexeme.startsWith('_')) _privateFields.add(name);
  }
}
