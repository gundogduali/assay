import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/source_lines.dart';

/// Reports a pragma that asks a compiler to inline a body where there is
/// none: `@pragma('vm:prefer-inline')` on an abstract method, getter or
/// setter, or on a class, a mixin, an enum, an extension, an extension
/// type or a `typedef`. A compiler inlines the body of the function that
/// a call reaches; an abstract member has none, and an override does not
/// take the pragma over, so it asks for nothing.
///
/// The pragmas are `vm:prefer-inline`, `dart2js:prefer-inline`,
/// `dart2js:tryInline` and `wasm:prefer-inline`, given to the `pragma` of
/// `dart:core`. An `external` member is not reported, since its body is
/// written elsewhere, and neither is a field or a variable.
///
/// A violation covers the annotation. Its fix deletes it, with its line
/// where nothing else stands on that line, and is withheld where a comment
/// other than the documentation comment of the declaration stands before
/// it.
final class InlinePragmaWithoutBody extends Rule {
  /// Creates the rule.
  const InlinePragmaWithoutBody();

  @override
  String get name => 'inline_pragma_without_body';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This pragma asks to inline a body, but what it annotates has no body '
      'to inline.';

  @override
  String get howToFix =>
      'Delete the pragma, or put it on the member that has the body.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Delete the pragma',
    write: _delete,
    isAvailableAt: _isDeletable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final annotations = <Annotation>[];
    unit.unit.accept(_NeedlessPragmas(annotations));
    return [
      for (final annotation in annotations) violationAt(unit, annotation),
    ];
  }
}

/// The pragmas that ask a compiler to inline the annotated body.
const _inliningPragmas = {
  'vm:prefer-inline',
  'dart2js:prefer-inline',
  'dart2js:tryInline',
  'wasm:prefer-inline',
};

/// Collects each inlining pragma on a declaration without a body.
final class _NeedlessPragmas extends GeneralizingAstVisitor<void> {
  _NeedlessPragmas(this._annotations);

  final List<Annotation> _annotations;

  @override
  void visitAnnotation(Annotation node) {
    if (_isNeedlessPragma(node)) _annotations.add(node);
  }
}

/// Whether [node] is an inlining pragma on a declaration without a body.
bool _isNeedlessPragma(Annotation node) =>
    _isInliningPragma(node) && _hasNoBody(node.parent);

/// Whether [node] gives the `pragma` of `dart:core` an inlining name.
bool _isInliningPragma(Annotation node) {
  final constructor = node.element;
  if (constructor is! ConstructorElement) return false;
  final owner = constructor.enclosingElement;
  if (owner.name != 'pragma' || !owner.library.isDartCore) return false;
  final first = node.arguments?.arguments.firstOrNull;
  return first is SimpleStringLiteral && _inliningPragmas.contains(first.value);
}

/// Whether [declaration] has no body a compiler could inline.
bool _hasNoBody(AstNode declaration) => switch (declaration) {
  MethodDeclaration(:final body, :final externalKeyword) =>
    body is EmptyFunctionBody && externalKeyword == null,
  ClassDeclaration() ||
  MixinDeclaration() ||
  EnumDeclaration() ||
  ExtensionDeclaration() ||
  ExtensionTypeDeclaration() ||
  ClassTypeAlias() ||
  FunctionTypeAlias() ||
  GenericTypeAlias() => true,
  _ => false,
};

/// The annotation of the violation at [site], or `null` where there is
/// none to delete.
Annotation? _annotationAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final annotation = node?.thisOrAncestorOfType<Annotation>();
  return annotation != null &&
          annotation.offset == site.offset &&
          !_hasPlainCommentBefore(annotation) &&
          _isNeedlessPragma(annotation)
      ? annotation
      : null;
}

/// Whether a comment other than a documentation comment stands before
/// [annotation]: a documentation comment stays with the declaration.
bool _hasPlainCommentBefore(Annotation annotation) {
  for (
    Token? comment = annotation.beginToken.precedingComments;
    comment != null;
    comment = comment.next
  ) {
    final text = comment.lexeme;
    if (!text.startsWith('///') && !text.startsWith('/**')) return true;
  }
  return false;
}

bool _isDeletable(FixSite site) => _annotationAt(site) != null;

void _delete(FixSite site, DartFileEditBuilder builder) {
  if (_annotationAt(site) case final annotation?) {
    builder.addDeletion(_rangeOf(annotation, site.unit.content));
  }
}

/// What a fix deletes to take [annotation] out of [content]: its whole
/// line where it stands alone on it, otherwise the annotation and the
/// spaces after it.
SourceRange _rangeOf(Annotation annotation, String content) {
  final lineStart = lineStartAt(content, annotation.offset);
  final lineEnd = lineEndAt(content, annotation.end);
  final before = content.substring(lineStart, annotation.offset);
  final after = content.substring(annotation.end, lineEnd);
  if (before.trim().isEmpty && after.trim().isEmpty) {
    final newline = content.indexOf('\n', lineEnd);
    final next = newline < 0 ? content.length : newline + 1;
    return SourceRange(lineStart, next - lineStart);
  }
  var end = annotation.end;
  while (end < content.length && content[end] == ' ') {
    end++;
  }
  return SourceRange(annotation.offset, end - annotation.offset);
}
