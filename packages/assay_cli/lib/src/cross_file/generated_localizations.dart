import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/entry_points.dart';
import 'package:assay_cli/src/cross_file/file_facts.dart';
import 'package:assay_cli/src/cross_file/localization_facts.dart';
import 'package:assay_cli/src/cross_file/project_uses.dart';

/// The results of `unused_l10n` for Flutter's localization generator
/// (`flutter gen-l10n`): each entry of a generated localization class that
/// nothing in the project uses, once, at its declaration in the class.
///
/// A use of the entry through the class counts, and a use through any of
/// its subtypes: the per-language classes of the generator, and a class of
/// the project's own. What the generated files themselves refer to does
/// not count: the file of the class, and each file it imports that
/// declares a subtype of it. A use from a test counts, and so does a name
/// used without an element anywhere in the project.
///
/// Never reported is an entry of a class in a file that is not judged, that
/// `unused_files` reports, or that only a condition of an import names,
/// and an entry that is part of the public API of a package that has one.
final class GeneratedLocalizations {
  /// Creates the results for [_project].
  GeneratedLocalizations(this._project) : _uses = ProjectUses(_project);

  final ProjectFacts _project;
  final ProjectUses _uses;

  /// The results, in any order.
  List<CrossFileFinding> findings() {
    final reached = reachedFiles(_project);
    final subtypes = <String, Set<String>>{};
    for (final file in _project.files) {
      for (final MapEntry(key: type, value: base)
          in file.code.localization.subtypes.entries) {
        (subtypes[base] ??= {}).add(type);
      }
    }
    return [
      for (final file in _project.files)
        if (file.isJudged &&
            reached.contains(file.path) &&
            !_uses.isBranch(file))
          for (final type in file.code.localization.classes)
            ..._findingsOf(type, file, subtypes[type.key] ?? const {}),
    ];
  }

  Iterable<CrossFileFinding> _findingsOf(
    LocalizationClassFact type,
    FileFacts file,
    Set<String> subtypes,
  ) {
    final used = _usesOutside(_outputOf(type, file));
    final packageRoot = _project.packages.packageOf(file.path)?.root;
    final arb = packageRoot == null
        ? null
        : _project.localizationSources.templateArbOf(packageRoot);
    bool isUsed(LocalizationEntryFact entry) =>
        used.contains(entry.key) ||
        subtypes.any((subtype) => used.contains('$subtype.${entry.name}')) ||
        _uses.isNamedWithoutElement(entry.name) ||
        _isPublicApi(entry, file);
    return [
      for (final entry in type.entries)
        if (!isUsed(entry))
          CrossFileFinding(
            path: file.path,
            range: entry.range,
            message: messageOf(entry.name, type.name, arb: arb),
            howToFix: howToFixOf(entry.name, arb: arb),
            evenWhereExcluded: true,
          ),
    ];
  }

  /// What a result says of the entry [entry] of the class [type], whose
  /// template ARB file is [arb] where it is known.
  static String messageOf(String entry, String type, {String? arb}) =>
      'Nothing in the project uses `$entry` of the generated localization '
      'class `$type`${arb == null ? '' : ', the key `$entry` of $arb'}.';

  /// How to fix a result of the entry [entry], whose template ARB file is
  /// [arb] where it is known.
  static String howToFixOf(String entry, {String? arb}) =>
      'Delete `$entry` from ${arb ?? 'the template ARB file'} and the other '
      'ARB files if nothing needs it, and generate the localizations again.';

  /// The paths of the files the generator wrote for [type], declared in
  /// [file]: that file, and each file it imports that declares a subtype
  /// of the class.
  Set<String> _outputOf(LocalizationClassFact type, FileFacts file) => {
    file.path,
    for (final path in file.reaches)
      if (_project.byPath[path]?.code.localization.subtypes.containsValue(
            type.key,
          ) ??
          false)
        path,
  };

  /// What every file of the project uses that is not among [output].
  Set<String> _usesOutside(Set<String> output) => {
    for (final file in _project.files)
      if (!output.contains(file.path)) ...file.code.uses,
  };

  bool _isPublicApi(LocalizationEntryFact entry, FileFacts file) {
    final declaration = _uses.declarationOf(entry.key);
    return declaration != null && _uses.isPublicApi(declaration, file);
  }
}
