import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/sdk_diagnostic.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// The SDK lint that asks for the simplest path in the URI of a directive.
const _simpleDirectivePaths = SdkDiagnostic.lint(
  'simple_directive_paths',
  since: SdkRelease(3, 12),
);

/// Reports the URI of an `import`, an `export`, a `part` or a `part of`
/// directive, or of a configuration of one, whose path holds a doubled
/// slash: `import 'src//state.dart';`.
///
/// The URI resolves, so nothing else says a word, but it is a second
/// spelling of the file: a program that imports the file under both
/// spellings loads it as two libraries, each with its own top-level
/// variables, so a counter one part of the program changes stays as it is
/// for the other.
///
/// The slashes of a scheme and its authority, `file:///`, are no doubled
/// slash. A `package:` or `dart:` URI with one does not resolve at all,
/// which the analyzer reports as an error of its own; it is not reported
/// here.
///
/// A violation covers the URI. Its fix writes a single slash for each run
/// of them in the path, where the URI is written without escapes and
/// interpolations.
///
/// From Dart 3.12 on, the SDK lint `simple_directive_paths` reports a
/// relative URI with a doubled slash as well where a project switches it
/// on, and the rule leaves the place to it. The lint leaves out a URI with
/// a scheme or an absolute path, `file:///a//b.dart` or `/a//b.dart`, which
/// the rule reports on every SDK.
final class DoubledSlashInUri extends Rule {
  /// Creates the rule.
  const DoubledSlashInUri();

  @override
  String get name => 'doubled_slash_in_uri';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This URI has a doubled slash: it is a second spelling of the file, '
      'under which a program loads the library a second time, with '
      'variables of its own.';

  @override
  String get howToFix => 'Write a single slash.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Write a single slash',
    write: _collapse,
    isAvailableAt: _isCollapsible,
  );

  @override
  SdkDiagnostic get reportedBySdk => _simpleDirectivePaths;

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final uris = <StringLiteral>[];
    unit.unit.accept(_DoubledSlashes(uris));
    return [
      for (final uri in uris)
        violationAt(
          unit,
          uri,
          isOutsideSdkDiagnostic: !_isRelative(uri.stringValue ?? ''),
        ),
    ];
  }
}

/// Whether [value], the value of a URI, is a relative one: it has no scheme,
/// no authority and no absolute path. Of the URIs with a doubled slash, the
/// SDK lint of simple directive paths reports those.
bool _isRelative(String value) => switch (Uri.tryParse(value)) {
  final uri? => !uri.hasScheme && !uri.hasAuthority && !uri.hasAbsolutePath,
  null => false,
};

/// A URI split into its scheme and authority, and the rest.
final RegExp _uriParts = RegExp('^((?:[a-zA-Z][a-zA-Z0-9+.-]*:)?(?://[^/]*)?)');

/// Whether [uri], the value of a URI of a directive, has a doubled slash
/// in its path and a scheme under which it resolves.
bool _hasDoubledSlash(String uri) {
  final head = _uriParts.firstMatch(uri)?.group(1) ?? '';
  if (head.startsWith('package:') || head.startsWith('dart:')) return false;
  return uri.substring(head.length).contains('//');
}

/// Collects each URI of a directive or a configuration that has a doubled
/// slash.
final class _DoubledSlashes extends RecursiveAstVisitor<void> {
  _DoubledSlashes(this._uris);

  final List<StringLiteral> _uris;

  @override
  void visitImportDirective(ImportDirective node) {
    _judge(node.uri);
    super.visitImportDirective(node);
  }

  @override
  void visitExportDirective(ExportDirective node) {
    _judge(node.uri);
    super.visitExportDirective(node);
  }

  @override
  void visitPartDirective(PartDirective node) {
    _judge(node.uri);
    super.visitPartDirective(node);
  }

  @override
  void visitPartOfDirective(PartOfDirective node) {
    if (node.uri case final uri?) _judge(uri);
    super.visitPartOfDirective(node);
  }

  @override
  void visitConfiguration(Configuration node) {
    _judge(node.uri);
    super.visitConfiguration(node);
  }

  void _judge(StringLiteral uri) {
    if (uri.stringValue case final value? when _hasDoubledSlash(value)) {
      _uris.add(uri);
    }
  }
}

/// The URI the violation at [site] covers, where it is written as the
/// plain text of its value, with the range of that text.
(SimpleStringLiteral, SourceRange)? _plainUriAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! SimpleStringLiteral ||
      node.offset != site.offset ||
      node.length != site.length) {
    return null;
  }
  final range = SourceRange(
    node.contentsOffset,
    node.contentsEnd - node.contentsOffset,
  );
  final written = site.unit.content.substring(range.offset, range.end);
  return written == node.value && _hasDoubledSlash(written)
      ? (node, range)
      : null;
}

bool _isCollapsible(FixSite site) => _plainUriAt(site) != null;

void _collapse(FixSite site, DartFileEditBuilder builder) {
  if (_plainUriAt(site) case (final node, final range)) {
    final value = node.value;
    final head = _uriParts.firstMatch(value)?.group(1) ?? '';
    final path = value.substring(head.length).replaceAll(RegExp('/{2,}'), '/');
    builder.addSimpleReplacement(range, '$head$path');
  }
}
