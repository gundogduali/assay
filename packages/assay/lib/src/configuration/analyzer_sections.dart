import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/merged_options.dart';
import 'package:yaml/yaml.dart';

/// What the files of one read set in the sections the analyzer reads for
/// itself: the excluded paths, the severities and the strict language modes
/// under `analyzer`, and the SDK lints under `linter`.
///
/// The sections are merged as the analyzer merges them, and read from the
/// merged whole as the analyzer reads them: see [MergedValue]. A file is
/// merged with the files it includes first, and the result over the files
/// before it. So one line can take away what a preset set: a `linter.rules`
/// or an `analyzer.errors` that is written as a number or a word drops
/// every lint or severity of the files below it. What is written wrongly
/// there is the analyzer's to report; here it is read with the effect it
/// has.
final class AnalyzerSections {
  static const _analyzer = 'analyzer';
  static const _linter = 'linter';

  /// What the analyzer takes as a severity that silences a diagnostic.
  static const _ignored = {'ignore', 'false'};

  /// The severity that [_ignored] is read as.
  static const _ignore = 'ignore';

  /// What the analyzer takes as a severity that reports a diagnostic.
  static const _reported = {'error', 'warning', 'info'};

  /// The severity of an SDK lint that switches it off.
  static const _disable = 'disable';

  /// The merged sections of the files that are being read, each with the
  /// files it includes, the innermost last. The first is of the project's
  /// own file, and is what is left when every file is read.
  final List<MergedMap> _open = [const MergedMap()];

  /// Starts the reading of a file that another includes. What it and the
  /// files it includes set is merged apart from the files before it, until
  /// [close] merges the result over them.
  void open() => _open.add(const MergedMap());

  /// Ends the reading of the file that [open] started: merges what it and
  /// the files it includes set over the files before it.
  void close() {
    final included = _open.removeLast();
    _open.last = _open.last.withEntriesOf(included);
  }

  /// Merges the `analyzer` and the `linter` section of [options], the
  /// content of [file], over the files that [file] includes.
  void apply(Uri file, YamlMap options) {
    _open.last = _open.last.withEntriesOf(
      MergedMap({
        for (final section in const [_analyzer, _linter])
          if (options.nodes[section] case final node?)
            section: MergedValue.of(node, file),
      }),
    );
  }

  /// The path globs of `analyzer.exclude`, each with the file it is written
  /// in.
  List<AnalyzerExcludePattern> get exclude => List.unmodifiable([
    if (_open.first.mapAt(_analyzer)?.entries['exclude'] case MergedList(
      :final items,
    ))
      for (final item in items)
        if (item case MergedScalar(value: final String pattern, :final file))
          AnalyzerExcludePattern(pattern: pattern, file: file),
  ]);

  /// The severities in effect under `analyzer.errors`, by the code of the
  /// diagnostic in lower case: `error`, `warning`, `info` or `ignore`, which
  /// `false` is read as. Of two entries whose codes differ in case only,
  /// the analyzer takes the one that was written first; an entry whose
  /// value is no severity gives the code none.
  Map<String, ConfiguredValue<String>> get errors {
    final errors = <String, ConfiguredValue<String>>{};
    final written = _open.first.mapAt(_analyzer)?.mapAt('errors')?.entries;
    for (final MapEntry(key: code, value: entry)
        in (written ?? const {}).entries) {
      final severity = _severityOf(entry);
      if (severity == null) continue;
      errors.putIfAbsent(code.toLowerCase(), () => severity);
    }
    return Map.unmodifiable(errors);
  }

  /// The severity that [written], the value of an entry of
  /// `analyzer.errors`, gives its code, or `null` when it gives none.
  static ConfiguredValue<String>? _severityOf(MergedValue written) {
    if (written is! MergedScalar) return null;
    final text = '${written.value}'.toLowerCase();
    final severity = _ignored.contains(text) ? _ignore : text;
    return severity == _ignore || _reported.contains(severity)
        ? ConfiguredValue(severity, written.file)
        : null;
  }

  /// The strict language modes that the files name under
  /// `analyzer.language`, each with whether it is on. A mode is on with
  /// `true` and off with anything else that is written for it, and its key
  /// is read as it is written, upper and lower case apart.
  Map<String, ConfiguredValue<bool>> get languageModes {
    final written = _open.first.mapAt(_analyzer)?.mapAt('language')?.entries;
    return Map.unmodifiable({
      for (final mode in strictLanguageModes)
        if (written?[mode] case MergedScalar(:final value, :final file))
          mode: ConfiguredValue(value == true, file),
    });
  }

  /// The SDK lints in effect under `linter.rules`, by the name of the lint
  /// in lower case, each with whether it is switched on: a list switches
  /// every name on, and a map switches a name on with `true` or a severity,
  /// and off with `false` or `disable`. Of two entries whose names differ
  /// in case only, the analyzer takes the one that was written last. A name
  /// whose value is none of these is off: the analyzer takes no such entry.
  Map<String, ConfiguredValue<bool>> get sdkLints {
    final lints = <String, ConfiguredValue<bool>>{};
    switch (_open.first.mapAt(_linter)?.entries['rules']) {
      case MergedList(:final items):
        for (final item in items) {
          if (item case MergedScalar(value: final String name, :final file)) {
            lints[name.toLowerCase()] = ConfiguredValue(true, file);
          }
        }
      case MergedMap(:final entries):
        entries.forEach((name, written) => _applyLint(lints, name, written));
      case MergedScalar() || null:
    }
    return Map.unmodifiable(lints);
  }

  /// Applies the entry of the lint named [name] in a map under
  /// `linter.rules`, whose value is [written], to [lints].
  static void _applyLint(
    Map<String, ConfiguredValue<bool>> lints,
    String name,
    MergedValue written,
  ) {
    final lint = name.toLowerCase();
    switch (written) {
      case MergedScalar(value: final bool isOn, :final file):
        lints[lint] = ConfiguredValue(isOn, file);
      case MergedScalar(value: final String severity, :final file):
        lints[lint] = ConfiguredValue(severity != _disable, file);
      case MergedScalar(:final file):
        lints.putIfAbsent(lint, () => ConfiguredValue(false, file));
      case MergedMap(:final entries):
        // A map groups lints under a name of the project's choice.
        for (final MapEntry(key: grouped, :value) in entries.entries) {
          if (value is MergedScalar) _applyLint(lints, grouped, value);
        }
      case MergedList():
    }
  }
}
