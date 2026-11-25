import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:meta/meta.dart';

/// Finds the coverable lines of the code of a compilation unit, as
/// `coverableLinesOf` describes them: the lines of its calls, operators,
/// reads, allocations, tests and closures. What declares code is read by
/// the class that extends this one.
abstract base class CoverableCode extends RecursiveAstVisitor<void> {
  /// Creates the reading of the code of [unit], with the lines of its
  /// text.
  CoverableCode(this._lineInfo, CompilationUnit unit)
    : _prefixes = {
        for (final directive in unit.directives)
          if (directive case ImportDirective(:final prefix?)) prefix.name,
      };

  final LineInfo _lineInfo;

  /// The import prefixes of the unit: a name that is one of them reads no
  /// member of `this`.
  final Set<String> _prefixes;

  /// The coverable lines found so far.
  final found = <int>{};

  /// The names that a bare name in the instance member being read can be
  /// without reading a member of `this`; `null` outside an instance member,
  /// where no bare name reads one.
  Set<String>? _notOnThis;

  /// Whether the pattern being read is one that cannot fail, which tests
  /// the type of no value.
  var _irrefutable = false;

  /// Counts the line of [token].
  @protected
  void at(Token token) =>
      found.add(_lineInfo.getLocation(token.offset).lineNumber);

  /// Reads what [read] visits as inside an instance member in which a bare
  /// name that is one of [notOnThis] reads no member of `this`, or as
  /// outside one when it is `null`.
  @protected
  void withNamesNotOnThis(Set<String>? notOnThis, void Function() read) {
    final outer = _notOnThis;
    _notOnThis = notOnThis;
    read();
    _notOnThis = outer;
  }

  @override
  void visitComment(Comment node) {}

  @override
  void visitAnnotation(Annotation node) {}

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    // A constant runs no code, and the VM counts no line of the
    // initializer of a late local variable.
    if (node.isConst || node.isLate) return;
    super.visitVariableDeclarationList(node);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {
    if (node.parent is! FunctionDeclaration) at(node.beginToken);
    node.body.accept(this);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    // The VM compiles a call of `identical` to a comparison.
    final isComparison =
        node.target == null && node.methodName.name == 'identical';
    if (!isComparison) at(node.methodName.token);
    super.visitMethodInvocation(node);
  }

  @override
  void visitFunctionExpressionInvocation(FunctionExpressionInvocation node) {
    at(node.argumentList.leftParenthesis);
    super.visitFunctionExpressionInvocation(node);
  }

  @override
  void visitDotShorthandInvocation(DotShorthandInvocation node) {
    at(node.period);
    super.visitDotShorthandInvocation(node);
  }

  @override
  void visitDotShorthandConstructorInvocation(
    DotShorthandConstructorInvocation node,
  ) {
    if (node.isConst) return;
    at(node.period);
    super.visitDotShorthandConstructorInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.isConst) return;
    at(node.constructorName.beginToken);
    node.argumentList.accept(this);
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    final operator = node.operator.type;
    final isCall =
        operator != TokenType.AMPERSAND_AMPERSAND &&
        operator != TokenType.BAR_BAR &&
        operator != TokenType.QUESTION_QUESTION &&
        !(operator.isEqualityOperator && _comparesWithNull(node));
    if (isCall) at(node.operator);
    super.visitBinaryExpression(node);
  }

  static bool _comparesWithNull(BinaryExpression node) =>
      node.leftOperand is NullLiteral || node.rightOperand is NullLiteral;

  @override
  void visitPrefixExpression(PrefixExpression node) {
    if (node.operator.type != TokenType.BANG) at(node.operator);
    super.visitPrefixExpression(node);
  }

  @override
  void visitPostfixExpression(PostfixExpression node) {
    if (node.operator.type != TokenType.BANG) at(node.operator);
    super.visitPostfixExpression(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final operator = node.operator.type;
    if (operator != TokenType.EQ &&
        operator != TokenType.QUESTION_QUESTION_EQ) {
      at(node.operator);
    }
    super.visitAssignmentExpression(node);
  }

  @override
  void visitIndexExpression(IndexExpression node) {
    at(node.leftBracket);
    super.visitIndexExpression(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    // What is read through a type or an import prefix is static: a
    // constant more often than not, and the VM counts the read of a static
    // field only where the field is initialized lazily.
    final prefix = node.prefix.name;
    if (!_prefixes.contains(prefix) && !_isTypeName(prefix)) {
      at(node.identifier.token);
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    at(node.propertyName.token);
    super.visitPropertyAccess(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final notOnThis = _notOnThis;
    if (notOnThis == null || !_readsByName(node)) return;
    final name = node.name;
    if (!notOnThis.contains(name) &&
        !_prefixes.contains(name) &&
        !_isTypeName(name)) {
      at(node.token);
    }
  }

  /// Whether [node] is a name on its own, and not the member a call, a
  /// read through a dot or a type names.
  static bool _readsByName(SimpleIdentifier node) => switch (node.parent) {
    MethodInvocation(:final methodName) => methodName != node,
    PrefixedIdentifier(:final identifier) => identifier != node,
    PropertyAccess() || ConstructorName() || DotShorthandInvocation() => false,
    _ => true,
  };

  /// Whether [name] is the name of a type: it starts with a capital
  /// letter, after any underscores, or is one of the built-in types that
  /// do not.
  static bool _isTypeName(String name) {
    final letters = name.replaceFirst(_leadingUnderscores, '');
    return _lowerCaseTypes.contains(name) ||
        letters.isNotEmpty && letters[0] != letters[0].toLowerCase();
  }

  @override
  void visitListLiteral(ListLiteral node) {
    if (node.isConst) return;
    at(node.leftBracket);
    _elementsOf(node.elements);
    super.visitListLiteral(node);
  }

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    // The VM counts the line of a map as it counts a list's, and none of
    // a set.
    if (node.isConst) return;
    final isMap =
        node.typeArguments?.arguments.length == 2 ||
        node.elements.any((element) => element is MapLiteralEntry);
    if (isMap) at(node.leftBracket);
    _elementsOf(node.elements);
    super.visitSetOrMapLiteral(node);
  }

  /// Counts each of [elements] where one of them is a `for`, an `if` or a
  /// spread: the literal is then built element by element.
  void _elementsOf(NodeList<CollectionElement> elements) {
    final builtOneByOne = elements.any(
      (element) =>
          element is ForElement ||
          element is IfElement ||
          element is SpreadElement,
    );
    if (!builtOneByOne) return;
    for (final element in elements) {
      if (!_isConstant(element)) at(element.beginToken);
    }
  }

  static bool _isConstant(CollectionElement element) => switch (element) {
    InstanceCreationExpression(:final isConst) => isConst,
    TypedLiteral(:final isConst) => isConst,
    _ => false,
  };

  @override
  void visitRecordLiteral(RecordLiteral node) {
    if (!node.isConst) super.visitRecordLiteral(node);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    if (node.parent is! AdjacentStrings) at(node.endToken);
    super.visitStringInterpolation(node);
  }

  @override
  void visitAdjacentStrings(AdjacentStrings node) {
    // The VM counts adjacent strings at the token before them.
    if (node.strings.any((string) => string is StringInterpolation)) {
      at(node.beginToken.previous ?? node.beginToken);
    }
    super.visitAdjacentStrings(node);
  }

  @override
  void visitAwaitExpression(AwaitExpression node) {
    at(node.awaitKeyword);
    super.visitAwaitExpression(node);
  }

  @override
  void visitIsExpression(IsExpression node) {
    at(node.isOperator);
    super.visitIsExpression(node);
  }

  @override
  void visitAssertStatement(AssertStatement node) {
    at(node.condition.beginToken);
    super.visitAssertStatement(node);
  }

  @override
  void visitAssertInitializer(AssertInitializer node) {
    at(node.condition.beginToken);
    super.visitAssertInitializer(node);
  }

  @override
  void visitForStatement(ForStatement node) {
    if (node.forLoopParts is ForEachParts) at(node.forKeyword);
    super.visitForStatement(node);
  }

  @override
  void visitForElement(ForElement node) {
    if (node.forLoopParts is ForEachParts) at(node.forKeyword);
    super.visitForElement(node);
  }

  @override
  void visitCatchClause(CatchClause node) {
    // A clause for every object tests no type.
    final (on, type) = (node.onKeyword, node.exceptionType);
    final testsType =
        type is! NamedType ||
        !const {'Object', 'dynamic'}.contains(type.name.lexeme);
    if (on != null && type != null && testsType) at(on);
    super.visitCatchClause(node);
  }

  @override
  void visitPatternVariableDeclaration(PatternVariableDeclaration node) =>
      _irrefutably(() => super.visitPatternVariableDeclaration(node));

  @override
  void visitPatternAssignment(PatternAssignment node) =>
      _irrefutably(() => super.visitPatternAssignment(node));

  @override
  void visitForEachPartsWithPattern(ForEachPartsWithPattern node) =>
      _irrefutably(() => super.visitForEachPartsWithPattern(node));

  void _irrefutably(void Function() read) {
    final outer = _irrefutable;
    _irrefutable = true;
    read();
    _irrefutable = outer;
  }

  @override
  void visitConstantPattern(ConstantPattern node) {
    // A test for `null` is a comparison, which the VM does not count.
    if (node.expression is! NullLiteral) at(node.beginToken);
  }

  @override
  void visitRelationalPattern(RelationalPattern node) {
    at(node.operator);
    super.visitRelationalPattern(node);
  }

  @override
  void visitObjectPattern(ObjectPattern node) {
    at(node.beginToken);
    super.visitObjectPattern(node);
  }

  @override
  void visitListPattern(ListPattern node) {
    at(node.beginToken);
    super.visitListPattern(node);
  }

  @override
  void visitMapPattern(MapPattern node) {
    at(node.beginToken);
    super.visitMapPattern(node);
  }

  @override
  void visitRecordPattern(RecordPattern node) {
    if (!_irrefutable) at(node.beginToken);
    super.visitRecordPattern(node);
  }

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    if (!_irrefutable && node.type != null) at(node.beginToken);
  }

  @override
  void visitWildcardPattern(WildcardPattern node) {
    if (!_irrefutable && node.type != null) at(node.beginToken);
  }
}

final _leadingUnderscores = RegExp('^_+');

/// The built-in types whose names start with a small letter.
const _lowerCaseTypes = {'bool', 'double', 'dynamic', 'int', 'num', 'void'};
