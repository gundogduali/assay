import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:assay_cli/src/coverage/coverable_code.dart';
import 'package:assay_cli/src/coverage/local_names.dart';

/// The coverable lines of the Dart source text [source], by assay's own
/// count: the lines the Dart VM would report as coverable, as far as the
/// syntax tree tells them, each counted from one.
///
/// The VM reports a line when it holds a point where the compiled code can
/// stop: the start of a function, a call, an operator that is a call, a
/// property read or written through a getter or a setter, an allocation, a
/// type test. The count reads the syntax tree of the text, without
/// resolving it, and takes these lines:
///
/// - the first line of each function, method, getter, setter, operator and
///   constructor that has code, its annotations included and its doc
///   comment not: an external one too, an abstract one, a redirecting
///   factory constructor and a constructor of an enum or an extension type
///   not;
/// - the line of each top-level and static variable whose initializer is
///   more than a number, a string without interpolation, a boolean or
///   `null`;
/// - in the code, each line that holds a call (but one of `identical`), an
///   operator other than `&&`, `||`, `??`, `!` and a comparison with
///   `null`, a read through a dot or an index (but through a type or an
///   import prefix), a read or a write of a member of `this` by its bare
///   name in an instance member, a list or a map that is not constant (and
///   each element of a list, set or map with a `for`, an `if` or a spread
///   among its elements), a closure, a string interpolation (at its last
///   line, or at the token before the adjacent strings it is one of),
///   `await`, a type test, the condition of an assertion, the `for` of a
///   loop over the elements of something, a `catch` for a type, and a
///   pattern that tests a value.
///
/// Not counted: a declaration of a class, mixin, enum or extension, an
/// instance field's initializer (but a closure in one that is not late),
/// what is constant, a set, a record, a `return`, `yield`, `throw`,
/// `break` or `continue` of nothing more than a name or a literal, an
/// assignment of a local variable, a cast, a late local variable's
/// initializer, braces, comments and empty lines.
///
/// The count cannot tell a read of a static field that is initialized
/// lazily from one that is not, a getter read through an import prefix
/// from a constant, a field of a record from a getter, nor an imported
/// top-level name from a member of `this`. So it differs from the VM's in
/// a few lines: by 31 of the 8,876 lines the VM reports in 149 files of
/// eleven packages of the package repository, and by the known few lines
/// of the measured table in the tests of this function.
Set<int> coverableLinesOf(String source) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  final lines = _CoverableLines(parsed);
  parsed.unit.accept(lines);
  return lines.found;
}

/// Finds the coverable lines of a compilation unit: those of what declares
/// code here, and those of the code itself as [CoverableCode] reads it.
final class _CoverableLines extends CoverableCode {
  _CoverableLines(ParseStringResult parsed)
    : super(parsed.lineInfo, parsed.unit);

  /// The token a declaration starts at as the VM counts it: its first
  /// annotation, or its first token after its doc comment.
  static Token _startOf(AnnotatedNode node) => switch (node.metadata) {
    [final first, ...] => first.beginToken,
    [] => node.firstTokenAfterCommentAndMetadata,
  };

  @override
  void visitEnumConstantDeclaration(EnumConstantDeclaration node) {}

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    at(_startOf(node));
    node.functionExpression.body.accept(this);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.isComplete) at(_startOf(node));
    _inMember(node.isStatic ? null : node, () => node.body.accept(this));
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    // The VM counts no line of a constructor of an enum or an extension
    // type, nor of a redirecting factory constructor.
    final inLoweredType =
        node.thisOrAncestorMatching(
          (ancestor) =>
              ancestor is EnumDeclaration ||
              ancestor is ExtensionTypeDeclaration,
        ) !=
        null;
    if (inLoweredType || node.redirectedConstructor != null) return;
    at(_startOf(node));
    _inMember(node.factoryKeyword != null ? null : node, () {
      node.initializers.accept(this);
      node.body.accept(this);
    });
  }

  /// Reads what [read] visits as inside [member], an instance member, or
  /// as outside one when it is `null`.
  void _inMember(ClassMember? member, void Function() read) =>
      withNamesNotOnThis(member == null ? null : namesNotOnThis(member), read);

  @override
  void visitConstructorFieldInitializer(ConstructorFieldInitializer node) =>
      node.expression.accept(this);

  @override
  void visitSuperConstructorInvocation(SuperConstructorInvocation node) {
    at(node.superKeyword);
    node.argumentList.accept(this);
  }

  @override
  void visitRedirectingConstructorInvocation(
    RedirectingConstructorInvocation node,
  ) {
    at(node.thisKeyword);
    node.argumentList.accept(this);
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) =>
      _variablesWithCode(node.variables);

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    final fields = node.fields;
    if (node.isStatic) {
      _variablesWithCode(fields);
      return;
    }
    // An instance field's initializer runs inside the constructors, and the
    // VM counts no line of it but those of a closure it holds; none at all
    // of a late field's, which runs when the field is first read.
    if (fields.isLate) return;
    for (final field in fields.variables) {
      if (field.initializer case final initializer?) {
        _inMember(null, () => _closuresIn(initializer));
      }
    }
  }

  /// Counts the variables of [list], top-level or static ones, that run
  /// code to be initialized.
  void _variablesWithCode(VariableDeclarationList list) {
    if (list.isConst) return;
    for (final variable in list.variables) {
      final initializer = variable.initializer;
      if (initializer == null || _isPlainLiteral(initializer)) continue;
      at(variable.name);
      _inMember(null, () => initializer.accept(this));
    }
  }

  static bool _isPlainLiteral(Expression expression) =>
      expression is IntegerLiteral ||
      expression is DoubleLiteral ||
      expression is BooleanLiteral ||
      expression is NullLiteral ||
      expression is SimpleStringLiteral;

  void _closuresIn(Expression expression) {
    for (final closure in outermostClosuresIn(expression)) {
      closure.accept(this);
    }
  }
}
