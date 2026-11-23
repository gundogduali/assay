import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:meta/meta.dart';

/// What reading the text of a comment as Dart came to.
@immutable
final class DartReading {
  const DartReading._({required this.isCode, this.endedBy});

  /// Reads [text], what a comment says.
  ///
  /// A text that cannot be read is no code. One that nests deeper than the
  /// parser, or the walk over what it parsed, can follow ends them with an
  /// error, as a sum of thousands of terms does; whatever they throw for one
  /// text says only that this text was not read, and is kept in [endedBy].
  factory DartReading.of(String text) {
    if (!_codeEnd.hasMatch(text) || _proseMark.hasMatch(text)) {
      return const DartReading._(isCode: false);
    }
    try {
      return DartReading._(
        isCode:
            _isStatements(text) || _isDeclarations(text) || _isMembers(text),
      );
    } on Object catch (error) {
      return DartReading._(isCode: false, endedBy: error);
    }
  }

  /// Whether the text is Dart code and nothing else.
  final bool isCode;

  /// What ended the reading before it was through, or `null` when the text
  /// was read to its end.
  final Object? endedBy;
}

/// Every statement, declaration, directive and class member ends with one
/// of these, so a text without them is not parsed at all.
final _codeEnd = RegExp('[;}]');

/// What only prose holds: a line that starts with a word in capitals which
/// a colon, a bracket or another word follows, as a marker comment does; or
/// an abbreviation of single letters with dots, such as `e.g.`.
final _proseMark = RegExp(
  r'^[ \t]*[A-Z][A-Z0-9_]+(?:[:(]|[ \t]+[A-Za-z])'
  r'|(?<![\w.])[A-Za-z]\.[A-Za-z]\.(?=[\s,:;)]|$)',
  multiLine: true,
);

/// Whether [text] is statements: what stands in the body of a function.
///
/// The body it is tried in is asynchronous and is that of a loop, so that
/// `await`, `yield`, `break` and `continue` are in place. A text with a
/// statement that says nothing is not counted: `note: check();` is prose.
bool _isStatements(String text) {
  final parsed = parseString(
    content: 'void f() async { for (;;) {\n$text\n}}',
    throwIfDiagnostics: false,
  );
  if (parsed.errors.isNotEmpty) return false;
  // The text may close the brackets it was put in and open others. It is
  // statements only when the one loop is still all the function holds.
  if (parsed.unit.declarations case [
    FunctionDeclaration(
      functionExpression: FunctionExpression(
        body: BlockFunctionBody(
          block: Block(
            statements: [ForStatement(body: Block(:final statements))],
          ),
        ),
      ),
    ),
  ]) {
    return statements.isNotEmpty &&
        !statements.any(_saysNothing) &&
        !_namesProseAsType(parsed.unit);
  }
  return false;
}

/// Whether [statement] is one that code does not hold and prose can read
/// as: a statement with a label, an empty statement, or an expression that
/// only reads or computes a value, as `count == 0;` does.
bool _saysNothing(Statement statement) {
  if (statement is LabeledStatement || statement is EmptyStatement) {
    return true;
  }
  if (statement is! ExpressionStatement) return false;
  final expression = statement.expression.unParenthesized;
  return expression is Identifier ||
      expression is PropertyAccess ||
      expression is IndexExpression ||
      expression is Literal ||
      expression is BinaryExpression ||
      expression is AsExpression ||
      expression is IsExpression;
}

/// Whether [text] is what stands at the top of a file: directives and
/// declarations.
bool _isDeclarations(String text) {
  final parsed = parseString(content: text, throwIfDiagnostics: false);
  final unit = parsed.unit;
  return parsed.errors.isEmpty &&
      (unit.directives.isNotEmpty || unit.declarations.isNotEmpty) &&
      !_namesProseAsType(unit);
}

/// Whether [text] is members of a class. A method without a body is not
/// counted: `Call dispose();` is prose, and reads as one.
bool _isMembers(String text) {
  final parsed = parseString(
    content: 'class ${_classNameFor(text)} {\n$text\n}',
    throwIfDiagnostics: false,
  );
  if (parsed.errors.isNotEmpty) return false;
  // The text is members only when the one class is still all there is.
  if (parsed.unit.declarations case [ClassDeclaration(:final body)]) {
    return body.members.isNotEmpty &&
        !body.members.any(
          (member) =>
              member is MethodDeclaration && member.body is EmptyFunctionBody,
        ) &&
        !_namesProseAsType(parsed.unit);
  }
  return false;
}

/// The name of the class that [text] is tried in as members.
///
/// A constructor parses only in a class of its own name, so the class is
/// named after the first constructor the text seems to hold: the first line
/// that starts as a constructor does, with a name that a class can have. A
/// line such as `if (ready) {` starts the same way with a word of Dart's
/// own, and names nothing.
String _classNameFor(String text) {
  for (final match in _constructorStart.allMatches(text)) {
    final name = match.group(1);
    if (name != null && !Keyword.keywords.containsKey(name)) return name;
  }
  return 'C';
}

/// How a constructor starts a line: with the name of its class, which a
/// bracket follows, or a dot, a name and a bracket.
final _constructorStart = RegExp(
  r'^[ \t]*(?:(?:const|factory|external)[ \t]+)*([A-Za-z_$][\w$]*)'
  r'(?:\.[\w$]+)?[ \t]*\(',
  multiLine: true,
);

/// Whether the code in [unit] names a type as only prose does: `was x = 5;`
/// reads as a variable of the type `was`.
bool _namesProseAsType(CompilationUnit unit) {
  final finder = _ProseTypeFinder();
  unit.accept(finder);
  return finder.found;
}

/// Finds a type whose name starts in lower case and is none of Dart's own.
final class _ProseTypeFinder extends RecursiveAstVisitor<void> {
  /// Whether such a type was found.
  bool found = false;

  @override
  void visitNamedType(NamedType node) {
    final name = node.name.lexeme;
    if (node.importPrefix == null &&
        _lowerCaseStart.hasMatch(name) &&
        !_lowerCaseTypes.contains(name)) {
      found = true;
    }
    super.visitNamedType(node);
  }

  static final _lowerCaseStart = RegExp('^[a-z]');

  /// The types of Dart whose names start in lower case.
  static const _lowerCaseTypes = {
    'bool',
    'double',
    'dynamic',
    'int',
    'num',
    'void',
  };
}
