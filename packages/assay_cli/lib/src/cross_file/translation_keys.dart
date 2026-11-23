import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/localization_facts.dart';
import 'package:assay_cli/src/cross_file/localization_sources.dart';

/// The results of `unused_l10n` for easy_localization: each key of its
/// translation files that nothing in the project uses, once, in one of the
/// files.
///
/// The translation files are the JSON files directly in the directory
/// that the `path` of a widget `EasyLocalization` names, relative to the
/// root of the package that creates it. Where the `path` of any such
/// widget is not a constant string, nothing is reported for
/// easy_localization at all.
///
/// A key is used where one of these names it, or a key it is nested in, or
/// one of its forms:
///
/// - a string literal anywhere in the project, tests and generated code
///   among them, except in what the generator of easy_localization wrote;
/// - a constant of the keys class that the generator wrote (`LocaleKeys`)
///   used anywhere else;
/// - a string with interpolations that reads like a key built of parts,
///   which keeps alive every key that matches its constant parts;
/// - a link in a text of a translation file, as `@:brand`.
///
/// A key is reported in the translation file of the fallback locale, or
/// else of the start locale, where that file holds it, and else in the
/// first file in the order of their paths that holds it.
final class TranslationKeys {
  /// Creates the results for [_project].
  TranslationKeys(this._project);

  final ProjectFacts _project;

  LocalizationSources get _sources => _project.localizationSources;

  /// The results, in any order.
  List<CrossFileFinding> findings() {
    final setups = [
      for (final file in _project.files)
        for (final setup in file.code.localization.setups)
          (file: file.path, setup: setup),
    ];
    if (setups.isEmpty || setups.any((each) => each.setup.path == null)) {
      return const [];
    }
    final used = _UsedKeys(_project);
    final directories = <String>{};
    return [
      for (final (:file, :setup) in setups)
        if (_directoryOf(file, setup) case final directory?
            when directories.add(directory.path))
          ..._findingsIn(directory, setup, used),
    ];
  }

  /// What a result says of [key].
  static String messageOf(String key) =>
      'Nothing in the project uses the translation key `$key`.';

  /// How to fix a result of [key], a key of the translation files in
  /// [directory].
  static String howToFixOf(String key, String directory) =>
      'Delete `$key` from every translation file in $directory if nothing '
      'needs it.';

  ({String path, String shown})? _directoryOf(
    String file,
    TranslationSetupFact setup,
  ) {
    final root = _project.packages.packageOf(file)?.root;
    final path = setup.path;
    if (root == null || path == null) return null;
    return _sources.directoryOf(root, path);
  }

  Iterable<CrossFileFinding> _findingsIn(
    ({String path, String shown}) directory,
    TranslationSetupFact setup,
    _UsedKeys used,
  ) {
    final files = _inOrder(_sources.translationFilesIn(directory.path), setup);
    final links = {for (final file in files) ...file.links};
    final reported = <String>{};
    return [
      for (final file in files)
        for (final key in file.keys)
          if (reported.add(key.key) && !used.names(key, links))
            CrossFileFinding(
              path: file.path,
              range: key.range,
              message: messageOf(key.key),
              howToFix: howToFixOf(key.key, directory.shown),
            ),
    ];
  }

  /// [files] with the file of the fallback locale first, then the file of
  /// the start locale, then the others in the order of their paths.
  List<TranslationFile> _inOrder(
    List<TranslationFile> files,
    TranslationSetupFact setup,
  ) {
    final first = [
      for (final locale in [?setup.fallbackLocale, ?setup.startLocale])
        ?_fileOf(files, locale),
    ];
    return [
      ...first,
      for (final file in files)
        if (!first.contains(file)) file,
    ];
  }

  /// The file of [locale] among [files]: the one named like it, as `en-US`,
  /// or else the one named like its language, as `en`.
  TranslationFile? _fileOf(List<TranslationFile> files, String locale) {
    final language = locale.split('-').first;
    for (final name in [locale, language]) {
      for (final file in files) {
        if (_sources.localeOf(file.path) == name) return file;
      }
    }
    return null;
  }
}

/// What the project's code names as translation keys.
final class _UsedKeys {
  _UsedKeys(ProjectFacts project) {
    final constants = {
      for (final file in project.files) ...file.code.localization.keyConstants,
    };
    for (final file in project.files) {
      final localization = file.code.localization;
      if (localization.isTranslationKeysOutput) continue;
      _strings
        ..addAll(localization.strings)
        ..addAll([for (final use in file.code.uses) ?constants[use]]);
      _patterns.addAll(localization.patterns.map(_patternOf));
    }
    for (final string in _strings) {
      _parentsOfStrings.addAll(_parentsOf(string));
    }
  }

  final _strings = <String>{};
  final _parentsOfStrings = <String>{};
  final _patterns = <RegExp>[];

  /// Whether the code names [key], one of its forms or a key it is nested
  /// in, or whether one of [links] does.
  bool names(TranslationKey key, Set<String> links) =>
      key.names.any((name) => _isNamed(name, links));

  bool _isNamed(String name, Set<String> links) =>
      _strings.contains(name) ||
      links.contains(name) ||
      _parentsOfStrings.contains(name) ||
      _parentsOf(name).any(_strings.contains) ||
      _patterns.any((pattern) => pattern.hasMatch(name));

  /// The keys that [key] is nested in: `a` and `a.b` for `a.b.c`.
  static Iterable<String> _parentsOf(String key) {
    final parts = key.split('.');
    return [
      for (var count = 1; count < parts.length; count++)
        parts.take(count).join('.'),
    ];
  }

  /// What matches a string of the constant [parts], with anything between
  /// two of them.
  static RegExp _patternOf(List<String> parts) =>
      RegExp('^${parts.map(RegExp.escape).join('.*')}\$');
}
