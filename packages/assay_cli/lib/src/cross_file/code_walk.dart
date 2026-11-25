import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/call_walk.dart';
import 'package:assay_cli/src/cross_file/declaration_fact.dart';
import 'package:assay_cli/src/cross_file/declaration_syntax.dart';
import 'package:assay_cli/src/cross_file/element_keys.dart';
import 'package:assay_cli/src/cross_file/localization_notes.dart';
import 'package:assay_cli/src/cross_file/sdk_unused_code.dart';

/// The one walk over a file's syntax tree that collects what the
/// cross-file checks know of its code (see `CodeFacts`).
final class CodeWalk extends GeneralizingAstVisitor<void> {
  /// Creates the walk over a file, whose lines the given line information
  /// knows and whose types the given type system tells apart.
  /// [isOfTheProject] says whether the file at an absolute path is a file
  /// of the project. [isTranslationKeysOutput] says that the generator of
  /// easy_localization wrote the file.
  CodeWalk(
    this._lineInfo,
    TypeSystem typeSystem, {
    required bool Function(String path) isOfTheProject,
    bool isTranslationKeysOutput = false,
  }) : _isOfTheProject = isOfTheProject,
       calls = CallNotes(_lineInfo, typeSystem),
       localization = LocalizationNotes(
         _lineInfo,
         isTranslationKeysOutput: isTranslationKeysOutput,
       );

  final LineInfo _lineInfo;
  final bool Function(String path) _isOfTheProject;

  /// What the walk notes of the file's calls.
  final CallNotes calls;

  /// What the walk notes for the localization check.
  final LocalizationNotes localization;

  /// What the walk notes of the uses that the analyzer counts and the walk
  /// does not.
  final sdkUses = SdkUseNotes();

  /// The declarations found, in source order.
  final declarations = <DeclarationFact>[];

  /// The keys of the declarations referred to from outside themselves.
  final uses = <String>{};

  /// The names used without an element.
  final namesWithoutElement = <String>{};

  /// The keys of the enums used as a whole.
  final enumsUsedWhole = <String>{};

  /// The keys of the members linked to another of the same name.
  final linkedMembers = <String>{};

  /// Whether a declaration carries `@pragma('vm:entry-point')`.
  bool holdsEntryPointAnnotation = false;

  /// The keys of the declarations the walk is inside of, outermost first.
  final _within = <String>[];

  @override
  void visitDeclaration(Declaration node) {
    final element = node.declaredFragment?.element;
    sdkUses.within(node, element, () => _visitDeclaration(node, element));
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    // A function declared inside another is no declaration of the pass's,
    // and the analyzer tells a reference from it all the same.
    if (node.parent is! FunctionDeclarationStatement) {
      super.visitFunctionDeclaration(node);
      return;
    }
    sdkUses.within(
      node,
      node.declaredFragment?.element,
      () => super.visitFunctionDeclaration(node),
    );
  }

  @override
  void visitComment(Comment node) {
    sdkUses.inComment(() => super.visitComment(node));
  }

  void _visitDeclaration(Declaration node, Element? element) {
    final keyed = isScopeOfUses(node) ? keyOf(element) : null;
    if (keyed == null) {
      super.visitDeclaration(node);
      return;
    }
    _declare(node, element, keyed);
    if (element is InterfaceElement) {
      _linkHierarchyOf(element);
      calls.declareType(element);
      localization.declareType(element, keyed.key);
    }
    _within.add(keyed.key);
    super.visitDeclaration(node);
    _within.removeLast();
  }

  @override
  void visitAnnotation(Annotation node) {
    if (node.thisOrAncestorOfType<FunctionBody>() == null &&
        isEntryPointAnnotation(node)) {
      holdsEntryPointAnnotation = true;
    }
    super.visitAnnotation(node);
  }

  @override
  void visitNode(AstNode node) {
    _noteReferencesOf(node);
    calls.note(node, _within);
    localization.note(node);
    super.visitNode(node);
  }

  void _noteReferencesOf(AstNode node) {
    if (node is CompoundAssignmentExpression) {
      _use(node.readElement);
      _use(node.writeElement);
    }
    switch (node) {
      case SimpleIdentifier():
        _noteIdentifier(node);
      case SymbolLiteral(:final components):
        namesWithoutElement.addAll([
          for (final name in components) name.lexeme,
        ]);
      case SwitchStatement(:final expression) ||
          SwitchExpression(:final expression):
        _noteSwitchOver(expression.staticType);
      default:
        _use(_elementReferencedBy(node));
    }
  }

  void _noteIdentifier(SimpleIdentifier node) {
    // Naming a declaration to show or hide it does not use it.
    if (node.parent is Combinator) return;
    final element = node.element;
    if (element != null) {
      _use(element);
    } else if (_namesSomethingUnknown(node)) {
      namesWithoutElement.add(node.name);
    }
  }

  /// The element that [node] refers to without an identifier that names
  /// it: an operator, a type, a field of a pattern, an extension named in
  /// an override, the field of an initializing formal parameter, and the
  /// constructor of a call.
  static Element? _elementReferencedBy(AstNode node) => switch (node) {
    MethodReferenceExpression(:final element) => element,
    NamedType(:final element) || PatternField(:final element) => element,
    ExtensionOverride(:final element) => element,
    FieldFormalParameter(:final declaredFragment?) => declaredFragment.element,
    ConstructorName(:final element) => element,
    SuperConstructorInvocation(:final element) => element,
    RedirectingConstructorInvocation(:final element) => element,
    DotShorthandConstructorInvocation(:final element) => element,
    FunctionExpressionInvocation(:final element) => element,
    _ => null,
  };

  /// Whether [node], an identifier the analyzer knows no element of, names
  /// a declaration that may be in the project: a member called on a value
  /// of the type `dynamic`, or a name that does not resolve. It does not
  /// where it is the name of an argument or of a field of a record, part
  /// of the name of a library or of a condition of an import, or written
  /// to, which the assignment tells.
  static bool _namesSomethingUnknown(SimpleIdentifier node) {
    if (node.inSetterContext()) return false;
    return switch (node.parent) {
      Label() || DottedName() => false,
      PropertyAccess(:final realTarget) => realTarget.staticType is! RecordType,
      PrefixedIdentifier(:final prefix, :final identifier) =>
        identifier != node || prefix.staticType is! RecordType,
      _ => true,
    };
  }

  /// Notes a reference to [element], unless it is made from inside the
  /// declaration itself, where it may be one that the analyzer counts; and
  /// to the type or extension it is a member of, unless it is made from
  /// inside that.
  void _use(Element? element) {
    if (element == null) return;
    sdkUses.noteUse(element);
    final keyed = keyOf(element);
    if (keyed == null) return;
    if (!_within.contains(keyed.key)) {
      uses.add(keyed.key);
    } else {
      sdkUses.noteFromInside(element, keyed.key);
    }
    final container = keyed.container;
    if (container != null && !_within.contains(container)) {
      uses.add(container);
    }
    if (declarationOf(element) case FieldElement(
      name: 'values',
      enclosingElement: EnumElement(),
    ) when container != null) {
      enumsUsedWhole.add(container);
    }
  }

  void _noteSwitchOver(DartType? type) {
    if (type case InterfaceType(element: final EnumElement enumElement)) {
      if (keyOf(enumElement)?.key case final key?) enumsUsedWhole.add(key);
    }
  }

  void _declare(Declaration node, Element? element, ElementKey keyed) {
    if (element == null) return;
    if (declarationSyntaxOf(node) case final syntax?) {
      final declaration = _factOf(node, element, keyed, syntax);
      declarations.add(declaration);
      calls.declare(node, declaration);
    } else if (node case ConstructorDeclaration(name: null, :final typeName?)) {
      calls.declare(
        node,
        _factOf(node, element, keyed, (
          name: typeName.token,
          kind: DeclarationKind.constructor,
        )),
      );
    }
  }

  /// The fact of [node], which declares [element], known by [keyed], whose
  /// name and kind [syntax] gives. A constructor without a name has the
  /// name `new` of its own, as the analyzer gives it, and a result names it
  /// by its type.
  DeclarationFact _factOf(
    Declaration node,
    Element element,
    ElementKey keyed,
    ({Token name, DeclarationKind kind}) syntax,
  ) {
    final (:name, :kind) = syntax;
    final start = _lineInfo.getLocation(name.offset);
    final end = _lineInfo.getLocation(name.end);
    final container = element.enclosingElement;
    final isUnnamedConstructor =
        node is ConstructorDeclaration && node.name == null;
    final ownName = switch (element) {
      ExtensionElement(name: null) => '',
      _ when isUnnamedConstructor => 'new',
      _ => name.lexeme,
    };
    return DeclarationFact(
      key: keyed.key,
      kind: kind,
      simpleName: ownName,
      name: switch (container) {
        InstanceElement() when isUnnamedConstructor => shownNameOf(container),
        InstanceElement() => '${shownNameOf(container)}.$ownName',
        _ => shownNameOf(element),
      },
      range: ViolationRange(
        startLine: start.lineNumber,
        startColumn: start.columnNumber,
        endLine: end.lineNumber,
        endColumn: end.columnNumber,
      ),
      container: keyed.container,
      isKeptAlive: metadataOf(node).any(keepsAlive) || isPrivateGuard(node),
      reportedBySdk: SdkUnusedCode.of(element),
    );
  }

  /// Notes every member of the project that [type] links to another
  /// declaration of the same name in its hierarchy: where the type, or one
  /// of its supertypes, declares an instance member that another of them
  /// declares too.
  void _linkHierarchyOf(InterfaceElement type) {
    final declaringTypes = <String, int>{};
    final ofTheProject = <String, Set<String>>{};
    for (final declaring in [
      type,
      for (final supertype in type.allSupertypes) supertype.element,
    ]) {
      for (final (:name, :key) in _instanceMembersOf(declaring)) {
        declaringTypes[name] = (declaringTypes[name] ?? 0) + 1;
        if (key != null) (ofTheProject[name] ??= {}).add(key);
      }
    }
    for (final MapEntry(key: name, value: count) in declaringTypes.entries) {
      if (count > 1) linkedMembers.addAll(ofTheProject[name] ?? const {});
    }
  }

  /// The names of the instance members that [type] declares itself, each
  /// once, with the key of each that is a member of the project.
  Iterable<({String name, String? key})> _instanceMembersOf(
    InterfaceElement type,
  ) {
    final path = libraryPathOf(type);
    final isOfTheProject = path != null && _isOfTheProject(path);
    final members = <String, String?>{};
    for (final member in <Element>[
      ...type.fields,
      ...type.getters,
      ...type.setters,
      ...type.methods,
    ]) {
      final name = member.name;
      if (name == null || _isStatic(member)) continue;
      members[name] ??= isOfTheProject ? keyOf(member)?.key : null;
    }
    return [
      for (final MapEntry(key: name, value: key) in members.entries)
        (name: name, key: key),
    ];
  }

  static bool _isStatic(Element member) => switch (member) {
    ExecutableElement(:final isStatic) ||
    FieldElement(:final isStatic) => isStatic,
    _ => false,
  };
}

/// The name of [element] as a result names it: an extension without a
/// name by the type it extends.
String shownNameOf(Element element) => switch (element) {
  ExtensionElement(name: null, :final extendedType) =>
    'extension on ${extendedType.getDisplayString()}',
  _ => element.name ?? element.displayName,
};
