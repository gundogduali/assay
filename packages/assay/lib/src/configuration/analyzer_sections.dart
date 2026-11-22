import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:yaml/yaml.dart';

/// What the files of one read set in the sections the analyzer reads for
/// itself: the excluded paths and the severities under `analyzer`, and the
/// SDK lints under `linter`.
///
/// Each file is applied over the files before it, as the analyzer applies
/// it. What is written wrongly there is the analyzer's to report.
final class AnalyzerSections {
  final List<AnalyzerExcludePattern> _exclude = [];

  final Map<String, ConfiguredValue<String>> _errors = {};

  final Map<String, ConfiguredValue<bool>> _sdkLints = {};

  /// The path globs of `analyzer.exclude`, each with the file it is written
  /// in.
  List<AnalyzerExcludePattern> get exclude => List.unmodifiable(_exclude);

  /// The severities the files give under `analyzer.errors`, by the code of
  /// the diagnostic in lower case.
  Map<String, ConfiguredValue<String>> get errors => Map.unmodifiable(_errors);

  /// The SDK lints the files name under `linter.rules`, by the name of the
  /// lint in lower case, each with whether it is switched on.
  Map<String, ConfiguredValue<bool>> get sdkLints =>
      Map.unmodifiable(_sdkLints);

  /// Applies the `analyzer` and the `linter` section of [options], the
  /// content of [file].
  void apply(Uri file, YamlMap options) {
    _applyExclude(file, options.nodes['analyzer']);
    _applyErrors(file, options.nodes['analyzer']);
    _applySdkLints(file, options.nodes['linter']);
  }

  /// Adds the path globs of `analyzer.exclude` in [file] to those of the
  /// files before it, as the analyzer does. What is not a string there is
  /// the analyzer's to report.
  void _applyExclude(Uri file, YamlNode? analyzer) {
    if (analyzer is! YamlMap) return;
    final exclude = analyzer.nodes['exclude'];
    if (exclude is! YamlList) return;
    for (final node in exclude.nodes) {
      if (node case YamlScalar(value: final String pattern)) {
        final isKnown = _exclude.any(
          (known) => known.pattern == pattern && known.file == file,
        );
        if (isKnown) continue;
        _exclude.add(AnalyzerExcludePattern(pattern: pattern, file: file));
      }
    }
  }

  /// Applies the severities of `analyzer.errors` in [file] code by code
  /// over those of the files before it, as the analyzer does. A severity is
  /// kept as written, in lower case, whatever scalar it is: the analyzer
  /// reads `false` as `ignore`. What is no scalar there is the analyzer's
  /// to report.
  void _applyErrors(Uri file, YamlNode? analyzer) {
    if (analyzer is! YamlMap) return;
    final errors = analyzer.nodes['errors'];
    if (errors is! YamlMap) return;
    for (final (code, severity) in entriesOf(errors)) {
      if (severity is! YamlScalar || severity.value == null) continue;
      _errors[code.toLowerCase()] = ConfiguredValue(
        '${severity.value}'.toLowerCase(),
        file,
      );
    }
  }

  /// Applies the SDK lints of `linter.rules` in [file] name by name over
  /// those of the files before it, as the analyzer does: a list switches
  /// every name on, and a map switches a name on or off. A `linter`
  /// section that is no map drops what the files before it say, as it does
  /// for the analyzer.
  void _applySdkLints(Uri file, YamlNode? linter) {
    if (linter == null || linter.value == null) return;
    if (linter is! YamlMap) {
      _sdkLints.clear();
      return;
    }
    for (final MapEntry(key: name, value: isOn) in ruleMapOf(
      linter.nodes['rules'],
    ).entries) {
      _sdkLints[name.toLowerCase()] = ConfiguredValue(isOn, file);
    }
  }
}
