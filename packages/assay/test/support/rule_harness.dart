/// assay's own rule-test harness: source text and rule parameters in,
/// violations out.
///
/// The source lives in memory only. It is resolved for real by the analyzer
/// library, against the Dart SDK that runs the test.
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The violations of [rule] in [source].
///
/// [parameters] are the rule parameters of the test, by name; a rule parameter
/// that is not named has its default. [path] is where the source is placed in
/// the harness's in-memory package.
///
/// Throws [SourceDoesNotCompile] when [source] has a compile error, because a
/// file that does not compile is not judged.
Future<List<Violation>> violationsOf(
  Rule rule,
  String source, {
  Map<String, Object?> parameters = const {},
  String path = 'lib/source.dart',
}) async {
  final ruleParameters = RuleParameters(rule.parameterSchema, parameters);
  return _harness.resolved(
    path,
    source,
    (unit) => rule.violationsIn(ResolvedUnit.of(unit), ruleParameters),
  );
}

/// The absolute path of [path], a path inside the harness's in-memory package.
///
/// This is the file a violation carries for source placed at [path].
String harnessPath(String path) => _harness.absolute(path);

/// Matches a violation of the rule named [rule] that covers exactly the given
/// range. Lines and columns are one-based; the end is the position directly
/// after the last character.
Matcher isViolationOf(
  String rule, {
  required int startLine,
  required int startColumn,
  required int endLine,
  required int endColumn,
}) {
  final range = ViolationRange(
    startLine: startLine,
    startColumn: startColumn,
    endLine: endLine,
    endColumn: endColumn,
  );
  return isA<Violation>()
      .having((violation) => violation.rule, 'rule', rule)
      .having((violation) => violation.range, 'range', range);
}

/// Thrown by [violationsOf] when the source of a test does not compile.
final class SourceDoesNotCompile implements Exception {
  /// Creates the error for the compile errors [errors].
  SourceDoesNotCompile(this.errors);

  /// The compile errors, one line each.
  final List<String> errors;

  @override
  String toString() =>
      'The source of the test does not compile:\n${errors.join('\n')}';
}

final _Harness _harness = _Harness();

/// One in-memory package and one analysis context, shared by every test of a
/// test file so that the Dart SDK is loaded once.
final class _Harness {
  _Harness() {
    _provider
      ..setOverlay(
        absolute('analysis_options.yaml'),
        content: '',
        modificationStamp: 0,
      )
      ..setOverlay(
        absolute('.dart_tool/package_config.json'),
        content: _packageConfig,
        modificationStamp: 0,
      );
  }

  static const _packageConfig = '''
{
  "configVersion": 2,
  "packages": [
    {
      "name": "harness",
      "rootUri": "../",
      "packageUri": "lib/",
      "languageVersion": "3.11"
    }
  ]
}
''';

  /// A directory that does not exist on disk, so that nothing on the machine
  /// takes part in the resolution but the Dart SDK.
  final String _root = p.join(
    p.rootPrefix(Directory.current.absolute.path),
    'assay_rule_harness',
  );

  final OverlayResourceProvider _provider = OverlayResourceProvider(
    PhysicalResourceProvider.INSTANCE,
  );

  late final AnalysisContext _context = AnalysisContextCollection(
    includedPaths: [_root],
    resourceProvider: _provider,
  ).contextFor(_root);

  Future<void> _queue = Future.value();
  int _stamp = 0;

  String absolute(String path) => p.normalize(p.join(_root, path));

  /// Places [source] at [path], resolves it and returns what [read] makes of
  /// the resolved compilation unit. Calls run one after the other.
  Future<T> resolved<T>(
    String path,
    String source,
    T Function(ResolvedUnitResult unit) read,
  ) {
    final result = _queue.then((_) => _resolved(path, source, read));
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<T> _resolved<T>(
    String path,
    String source,
    T Function(ResolvedUnitResult unit) read,
  ) async {
    final file = absolute(path);
    _provider.setOverlay(file, content: source, modificationStamp: ++_stamp);
    try {
      return read(await _compiled(file));
    } finally {
      _provider.removeOverlay(file);
      _context.changeFile(file);
    }
  }

  Future<ResolvedUnitResult> _compiled(String file) async {
    _context.changeFile(file);
    await _context.applyPendingFileChanges();
    final unit = await _context.currentSession.getResolvedUnit(file);
    if (unit is! ResolvedUnitResult) {
      throw StateError('The analyzer did not resolve $file: $unit');
    }
    final errors = unit.diagnostics
        .where((diagnostic) => diagnostic.severity == Severity.error)
        .map((diagnostic) => _describe(unit, diagnostic))
        .toList();
    if (errors.isNotEmpty) throw SourceDoesNotCompile(errors);
    return unit;
  }

  String _describe(ResolvedUnitResult unit, Diagnostic diagnostic) {
    final location = unit.lineInfo.getLocation(diagnostic.offset);
    final relative = p.posix.joinAll(
      p.split(p.relative(unit.path, from: _root)),
    );
    return '$relative:${location.lineNumber}:${location.columnNumber}: '
        '${diagnostic.message}';
  }
}
