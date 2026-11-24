import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay_cli/src/cross_file/easy_localization_setups.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// A text that Dart source builds and that can name an asset: its constant
/// parts, with a part that is not constant between each two of them. A
/// text with one part is constant as a whole.
typedef TextShape = List<String>;

/// One text of a Dart file, with the declaration it lies in.
typedef PlacedText = ({TextShape shape, String? declaration});

/// What one Dart file holds that can name an asset, as the asset checks
/// read it: its string constants, each with the declaration it lies in,
/// and what each of its declarations refers to.
///
/// A declaration is named by a key that is the same in every file of the
/// project: the address of its library and its name, behind the name of
/// the type it is a member of.
@immutable
final class DartStrings {
  /// Creates what [texts] and [refersTo] hold of a file that is generated
  /// code or not, as [isGenerated] says.
  const DartStrings({
    required this.isGenerated,
    required this.texts,
    required this.refersTo,
  });

  /// Collects what the file that [resolved] is holds.
  factory DartStrings.of(ResolvedUnitResult resolved) {
    final collector = _Collector();
    resolved.unit.accept(collector);
    return DartStrings(
      isGenerated: _isGenerated(resolved),
      texts: collector.texts,
      refersTo: collector.refersTo,
    );
  }

  /// Whether the file is generated code: by the name of the file, which
  /// ends as the files of the common code generators end, or by the
  /// comment at its start, which says that it is generated and is not to
  /// be edited.
  final bool isGenerated;

  /// The texts of the file, each with the key of the declaration it lies
  /// in: the innermost member of a type, or the top-level declaration.
  /// `null` for a text outside every declaration.
  final List<PlacedText> texts;

  /// The keys of the declarations that each declaration of the file refers
  /// to, by the key of the declaration; under `null`, those that the file
  /// refers to outside every declaration.
  final Map<String?, Set<String>> refersTo;

  /// The endings of the names of generated files.
  static const _generatedEndings = [
    '.g.dart',
    '.gen.dart',
    '.freezed.dart',
    '.mocks.dart',
  ];

  /// What the comment at the start of a generated file says.
  static final _generatedHeader = RegExp(
    'generated.*do not (modify|edit)',
    caseSensitive: false,
  );

  static bool _isGenerated(ResolvedUnitResult resolved) {
    if (_generatedEndings.any(resolved.path.endsWith)) return true;
    for (
      Token? comment = resolved.unit.beginToken.precedingComments;
      comment != null;
      comment = comment.next
    ) {
      if (_generatedHeader.hasMatch(comment.lexeme)) return true;
    }
    return false;
  }
}

/// The key that names [element] in every file of the project, or `null`
/// for an element that is no declaration of a library or a member of one:
/// a local variable, a parameter, an element of no library.
String? declarationKeyOf(Element? element) {
  final declared = element?.baseElement;
  final library = declared?.library?.uri;
  final name = declared?.name;
  if (declared == null || library == null || name == null) return null;
  return switch (declared.enclosingElement) {
    LibraryElement() => '$library#$name',
    InstanceElement(name: final type?, enclosingElement: LibraryElement()) =>
      '$library#$type.$name',
    _ => null,
  };
}

/// The shape of the text that [expression] builds, or `null` for an
/// expression that builds no text of its own: a string literal, or `+` of
/// texts. A constant variable it names stands for its value.
TextShape? textShapeOf(Expression expression) => switch (expression) {
  SimpleStringLiteral(:final value) => [value],
  AdjacentStrings(:final strings) => _joined([
    for (final string in strings) textShapeOf(string) ?? _hole,
  ]),
  StringInterpolation(:final elements) => _joined([
    for (final element in elements)
      switch (element) {
        InterpolationString(:final value) => [value],
        InterpolationExpression(:final expression) => _partOf(expression),
      },
  ]),
  BinaryExpression(
    operator: Token(type: TokenType.PLUS),
    :final leftOperand,
    :final rightOperand,
  ) =>
    _joined([_partOf(leftOperand), _partOf(rightOperand)]),
  _ => null,
};

/// A part that is not constant.
const TextShape _hole = ['', ''];

/// The shape that [expression] gives a text it is a part of: its value
/// where it is constant, and else a part that is not.
TextShape _partOf(Expression expression) {
  if (textShapeOf(expression) case final shape?) return shape;
  final element = switch (expression) {
    Identifier(:final element) => element,
    PropertyAccess(:final propertyName) => propertyName.element,
    _ => null,
  };
  final variable = switch (element) {
    PropertyAccessorElement(:final variable) => variable,
    VariableElement() => element,
    _ => null,
  };
  if (variable == null || !variable.isConst) return _hole;
  final value = variable.computeConstantValue()?.toStringValue();
  return value == null ? _hole : [value];
}

/// The shape of [shapes] written one after the other.
TextShape _joined(List<TextShape> shapes) {
  final joined = <String>[''];
  for (final shape in shapes) {
    joined
      ..last += shape.first
      ..addAll(shape.skip(1));
  }
  return joined;
}

/// Collects the texts of a file with the declaration each lies in, and
/// what each declaration refers to.
final class _Collector extends RecursiveAstVisitor<void> {
  final List<PlacedText> texts = [];
  final Map<String?, Set<String>> refersTo = {};

  /// The key of the declaration the visit is in.
  String? _declaration;

  @override
  void visitClassDeclaration(ClassDeclaration node) => _within(node);

  @override
  void visitMixinDeclaration(MixinDeclaration node) => _within(node);

  @override
  void visitEnumDeclaration(EnumDeclaration node) => _within(node);

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) => _within(node);

  @override
  void visitExtensionTypeDeclaration(ExtensionTypeDeclaration node) =>
      _within(node);

  @override
  void visitMethodDeclaration(MethodDeclaration node) => _within(node);

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) =>
      _within(node);

  @override
  void visitEnumConstantDeclaration(EnumConstantDeclaration node) =>
      _within(node);

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (node.parent is CompilationUnit) return _within(node);
    super.visitFunctionDeclaration(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final declaration = node.parent?.parent;
    if (declaration is FieldDeclaration ||
        declaration is TopLevelVariableDeclaration) {
      return _within(node);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) =>
      _add(textShapeOf(node));

  @override
  void visitAdjacentStrings(AdjacentStrings node) {
    _add(textShapeOf(node));
    super.visitAdjacentStrings(node);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    _add(textShapeOf(node));
    super.visitStringInterpolation(node);
  }

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (node.parent is! BinaryExpression &&
        (node.staticType?.isDartCoreString ?? false)) {
      _add(textShapeOf(node));
    }
    super.visitBinaryExpression(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _addTranslationsOf(node);
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitSuperConstructorInvocation(SuperConstructorInvocation node) {
    _addTranslationsOf(node);
    super.visitSuperConstructorInvocation(node);
  }

  @override
  void visitRedirectingConstructorInvocation(
    RedirectingConstructorInvocation node,
  ) {
    _addTranslationsOf(node);
    super.visitRedirectingConstructorInvocation(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) => _refer(node.element);

  @override
  void visitNamedType(NamedType node) {
    _refer(node.element);
    super.visitNamedType(node);
  }

  @override
  void visitConstructorName(ConstructorName node) {
    _refer(node.element);
    super.visitConstructorName(node);
  }

  void _within(Declaration node) {
    final outer = _declaration;
    _declaration = declarationKeyOf(node.declaredFragment?.element) ?? outer;
    node.visitChildren(this);
    _declaration = outer;
  }

  /// A setup of easy_localization whose `path` is a constant names every
  /// file in that directory: easy_localization loads its translation
  /// files from there by the name of each locale.
  void _addTranslationsOf(AstNode node) {
    if (easyLocalizationPathOf(node) case final path?) {
      _add(['${p.posix.normalize(path)}/', '']);
    }
  }

  void _add(TextShape? shape) {
    if (shape != null) texts.add((shape: shape, declaration: _declaration));
  }

  void _refer(Element? element) {
    final key = declarationKeyOf(element);
    if (key != null) (refersTo[_declaration] ??= {}).add(key);
  }
}
