/// Runs a rule in the analyzer host for a test, through the analyzer's own
/// rule-testing package.
///
/// That package sees only the plugin adapter, so every test here judges the
/// rule and the adapter together. A fix is computed as the analysis server
/// computes it at a violation in the editor: by the wrapper the plugin
/// registers for the rule's diagnostic.
library;

import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/registry.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:analyzer_testing/utilities/utilities.dart';
import 'package:assay/assay.dart';
import 'package:assay/src/plugin/assay_plugin.dart';
import 'package:assay/src/plugin/rule_adapter.dart';
import 'package:assay/src/plugin/rule_parameter_provider.dart';
import 'package:test/test.dart';

import 'stand_in_packages.dart';

/// What the project of a test resolves against, beside the mock SDK of the
/// analyzer's rule-testing package, which declares only a part of
/// `dart:core`.
final class ResolvedAgainst {
  /// Creates what a project resolves against: the mock SDK with
  /// [coreDeclarations] added, and the stand-in packages as [usesFlutter]
  /// says.
  const ResolvedAgainst({this.coreDeclarations = '', this.usesFlutter});

  /// Dart source that the test adds to the `dart:core` of the mock SDK, for
  /// a rule that depends on a declaration the mock SDK leaves out.
  final String coreDeclarations;

  /// Whether the project of the test uses Flutter. It then has the stand-in
  /// packages among its packages, the ones assay's own rule-test harness
  /// resolves against, and a mock SDK with what the mock SDK leaves out and
  /// those packages use: a `dart:async` with the timers and the stream
  /// controller, a `dart:io` and a `dart:core` with the client of HTTP, the
  /// secure sockets and the parts of a URI, and a `dart:math`, a
  /// `dart:convert` and a `dart:typed_data` with the secure random
  /// generator, `utf8` and a list of bytes. A test of a rule of Dart scope
  /// that judges such code sets it as well. When it is `null`, the project
  /// of a rule of Flutter scope uses Flutter and the project of any other
  /// rule does not.
  final bool? usesFlutter;
}

/// Runs [body] against [rule] in the analyzer host.
///
/// [parameters] is the provider the plugin adapter takes the rule parameters
/// from; without one the rule has its defaults. [against] is what the
/// project of the test resolves against: the mock SDK as it is, with
/// Flutter for a rule of Flutter scope, unless given. No rule takes over
/// the violations of [rule]: it is judged alone.
Future<void> inAnalyzerHost(
  Rule rule,
  Future<void> Function(AnalyzerHost host) body, {
  RuleParameterProvider parameters = const DefaultRuleParameters(),
  ResolvedAgainst against = const ResolvedAgainst(),
}) => _inAnalyzerHost(
  rule,
  (parameters: parameters, takenOverBy: const []),
  against,
  body,
);

/// Runs [body] against [rule] in the analyzer host, with [takenOverBy], the
/// rules that take over the violations of [rule], given to its plugin
/// adapter as the plugin gives it those of its registry.
///
/// [parameters] is as for [inAnalyzerHost]; the project resolves against
/// the mock SDK as it is, with Flutter for a rule of Flutter scope.
Future<void> inAnalyzerHostTakenOverBy(
  List<Rule> takenOverBy,
  Rule rule,
  Future<void> Function(AnalyzerHost host) body, {
  RuleParameterProvider parameters = const DefaultRuleParameters(),
}) => _inAnalyzerHost(
  rule,
  (parameters: parameters, takenOverBy: takenOverBy),
  const ResolvedAgainst(),
  body,
);

/// What the plugin gives the adapter of the rule under test besides the
/// rule.
typedef _AdapterInputs = ({
  RuleParameterProvider parameters,
  List<Rule> takenOverBy,
});

Future<void> _inAnalyzerHost(
  Rule rule,
  _AdapterInputs adapter,
  ResolvedAgainst against,
  Future<void> Function(AnalyzerHost host) body,
) async {
  final host = AnalyzerHost._(
    rule,
    adapter,
    against.coreDeclarations,
    usesFlutter: against.usesFlutter ?? rule.scope == RuleScope.flutter,
  )..setUp();
  try {
    await body(host);
  } finally {
    await host.tearDown();
  }
}

/// The analyzer host of one test: an in-memory package in which the rule under
/// test is switched on.
///
/// The members of the analyzer's rule-testing package are all available, among
/// them `testFile` and `result`.
final class AnalyzerHost extends AnalysisRuleTest {
  AnalyzerHost._(
    this._rule,
    _AdapterInputs adapter,
    this._coreDeclarations, {
    required bool usesFlutter,
  }) : _usesFlutter = usesFlutter,
       _parameters = adapter.parameters,
       _takenOverBy = adapter.takenOverBy {
    rule = _adapter;
  }

  final Rule _rule;
  final RuleParameterProvider _parameters;
  final List<Rule> _takenOverBy;

  late final RuleAdapter _adapter = RuleAdapter(
    _rule,
    parameters: _parameters,
    onFailure: failures.add,
    takenOverBy: _takenOverBy,
  );

  /// What the plugin adapter told of the rule under test: every file in
  /// which the rule threw, in the order it was judged.
  final List<RuleFailure> failures = [];

  /// Dart source to add to the `dart:core` of the mock SDK.
  final String _coreDeclarations;

  /// Whether the project of the test uses Flutter.
  final bool _usesFlutter;

  @override
  void setUp() {
    super.setUp();
    if (_usesFlutter) _addStandInPackages();
    if (_coreDeclarations.isEmpty) return;
    // The mock SDK is source in the test's own file system, and nothing has
    // read it before the first file is resolved.
    final core = sdkRoot
        .getFolder('lib')
        .getFolder('core')
        .getFile('core.dart');
    core.writeAsStringSync('${core.readAsStringSync()}\n$_coreDeclarations');
  }

  /// Gives the project of the test the stand-in packages among its packages,
  /// each at its [standInPackageRoot], and the mock SDK what code that owns
  /// resources, talks to the network or does cryptography uses.
  void _addStandInPackages() {
    addResourceTypesToMockSdk(sdkRoot);
    addNetworkTypesToMockSdk(sdkRoot);
    addCryptographyTypesToMockSdk(sdkRoot);
    for (final MapEntry(key: name, value: files) in standInPackages.entries) {
      final package = newPackage(name);
      for (final MapEntry(key: path, value: content) in files.entries) {
        package.addFile(path, content);
      }
    }
    writeTestPackageConfig2();
  }

  /// Where the project of a test that uses Flutter holds the stand-in
  /// package named [package].
  String standInPackageRoot(String package) => convertPath('/package/$package');

  /// Asserts that [source] gets one violation of the rule at each of [places]
  /// and no other.
  ///
  /// Like assay's own rule-test harness, this refuses source that does not
  /// compile and leaves aside what the analyzer itself reports below error
  /// severity, such as dead code.
  Future<void> assertViolations(
    String source,
    List<ViolationRange> places,
  ) async {
    final diagnostics = await diagnosticsOf(source);
    final errors = diagnostics.where(
      (diagnostic) => diagnostic.severity == Severity.error,
    );
    if (errors.isNotEmpty) {
      fail(
        'The source of the test does not compile:\n'
        '${errors.map((error) => '${error.offset}: ${error.message}').join('\n')}',
      );
    }

    final lines = LineInfo.fromContent(source);
    int offsetOf(int line, int column) =>
        lines.getOffsetOfLine(line - 1) + column - 1;

    assertDiagnosticsIn(violationsAmong(diagnostics), [
      for (final place in places)
        lint(
          offsetOf(place.startLine, place.startColumn),
          offsetOf(place.endLine, place.endColumn) -
              offsetOf(place.startLine, place.startColumn),
        ),
    ]);
  }

  /// Gives the project of the test the `assay_lints` package among its
  /// packages, with the preset named [name] in it: the file that the address
  /// `package:assay_lints/<name>.yaml` names then holds [content].
  void shipPreset(String name, String content) {
    newPackage(Preset.package).addFile('lib/$name.yaml', content);
    writeTestPackageConfig2();
  }

  /// Gives the project of the test the root options file [options], written
  /// as a project writes it: an `include:`, an `assay:` key.
  ///
  /// What switches the rule under test on for the analyzer stays in the file,
  /// so [options] has no `analyzer:` and no `linter:` key of its own. The
  /// file is written before the first source is resolved.
  void writeOptions(String options) {
    newAnalysisOptionsYamlFile(
      testPackageRootPath,
      '${analysisOptionsContent(rules: [_adapter.name])}\n$options',
    );
  }

  /// The violations of the rule under test in [source], placed in the file
  /// at [path], a path relative to the root of the project of the test, with
  /// forward slashes.
  Future<List<Diagnostic>> violationsAt(String path, String source) async {
    final file = newFile('$testPackageRootPath/$path', source);
    return violationsAmong((await resolveFile(file.path)).diagnostics);
  }

  /// Every diagnostic the analyzer host has for [source], the analyzer's own
  /// among them.
  Future<List<Diagnostic>> diagnosticsOf(String source) async {
    testFile.writeAsStringSync(source);
    result = await resolveFile(testFile.path);
    return result.diagnostics;
  }

  /// The members of [diagnostics] that are violations of the rule under test.
  List<Diagnostic> violationsAmong(List<Diagnostic> diagnostics) => [
    for (final diagnostic in diagnostics)
      if (diagnostic.diagnosticCode == _adapter.diagnosticCode) diagnostic,
  ];

  /// The fix the editor is offered for the violation of the rule under
  /// test in [source] that is [at] in source order: what it is offered as,
  /// the identity of its kind, and the text it leaves; or `null` when the
  /// editor is offered no fix there.
  ///
  /// The fix is computed as the analysis server computes the fixes of a
  /// plugin at a diagnostic: by what the plugin registers for the code of
  /// the rule's diagnostic, given the resolved library and the diagnostic.
  /// Its edits are applied one after another, in the order the change
  /// holds them, as the editor applies them.
  Future<({String message, String id, String text})?> fixAt(
    String source, {
    int at = 0,
  }) async {
    final violations = violationsAmong(await diagnosticsOf(source))
      ..sort((a, b) => a.offset.compareTo(b.offset));
    final diagnostic = violations[at];
    final unit = result;
    final library = await unit.session.getResolvedLibraryContaining(unit.path);
    if (library is! ResolvedLibraryResult) {
      fail('The analyzer did not resolve the library of the test: $library');
    }
    final registered = _FixesOf();
    AssayPlugin(
      rules: RuleRegistry([_rule]),
      parameters: _parameters,
    ).register(registered);
    final generator = registered.byCode[_rule.name];
    if (generator == null) return null;
    final producer = generator(
      context: CorrectionProducerContext.createResolved(
        libraryResult: library,
        unitResult: unit,
        diagnostic: diagnostic,
        selectionOffset: diagnostic.offset,
        selectionLength: diagnostic.length,
      ),
    );
    final builder = ChangeBuilder(session: unit.session);
    await producer.compute(builder);
    final change = builder.sourceChange;
    final kind = producer.fixKind;
    if (change.edits.isEmpty || kind == null) return null;
    expect(change.edits.map((edit) => edit.file), [unit.path]);
    var text = source;
    for (final edit in change.edits.single.edits) {
      text = text.replaceRange(
        edit.offset,
        edit.offset + edit.length,
        edit.replacement,
      );
    }
    return (message: kind.message, id: kind.id, text: text);
  }

  /// [source] as the fix the editor is offered at the violation of the rule
  /// under test that is [at] in source order leaves it, or `null` when the
  /// editor is offered no fix there; see [fixAt].
  Future<String?> fixedAt(String source, {int at = 0}) async =>
      (await fixAt(source, at: at))?.text;
}

/// Records the fixes a plugin registers, by the name of the code of the
/// diagnostic each is registered for. Every other call is accepted and
/// does nothing.
final class _FixesOf implements PluginRegistry {
  final Map<
    String,
    CorrectionProducer<ParsedUnitResult> Function({
      required CorrectionProducerContext context,
    })
  >
  byCode = {};

  @override
  void registerFixForRule(
    DiagnosticCode code,
    CorrectionProducer<ParsedUnitResult> Function({
      required CorrectionProducerContext context,
    })
    generator,
  ) => byCode[code.lowerCaseName] = generator;

  @override
  Object? noSuchMethod(Invocation invocation) => null;
}

/// A provider that a test sets: the rule parameters every rule gets, the
/// files that are in an excluded path, the rules the rule map switches on,
/// and the diagnostics of the SDK that the analysis reports.
final class SetRuleParameters implements RuleParameterProvider {
  /// Creates a provider that gives every rule its defaults with [values] over
  /// them, judges no file whose path [isExcluded] accepts, has the rule
  /// map switch on the rules named [rulesOn], and has the analysis report
  /// the diagnostics of the SDK whose codes are [sdkReports].
  const SetRuleParameters({
    this.values = const {},
    this.isExcluded,
    this.rulesOn,
    this.sdkReports = const {},
  });

  /// The rule parameters of the test, by name.
  final Map<String, Object?> values;

  /// Whether the file at a path is in an excluded path. Without it, no file
  /// is.
  final bool Function(String path)? isExcluded;

  /// The names of the rules the rule map switches on. Without them, it
  /// switches on every rule.
  final Set<String>? rulesOn;

  /// The codes of the diagnostics of the SDK that the analysis reports.
  final Set<String> sdkReports;

  @override
  RuleParameters? parametersFor(Rule rule, ResolvedUnit unit) =>
      (isExcluded?.call(unit.path) ?? false)
      ? null
      : RuleParameters(rule.parameterSchema, values);

  @override
  bool switchesOn(Rule rule, ResolvedUnit unit) =>
      rulesOn?.contains(rule.name) ?? true;

  @override
  bool reportsSdkDiagnostic(SdkDiagnostic diagnostic, ResolvedUnit unit) =>
      sdkReports.contains(diagnostic.code);
}
