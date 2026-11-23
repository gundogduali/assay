import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/generated_localizations.dart';
import 'package:assay_cli/src/cross_file/translation_keys.dart';

/// `unused_l10n`: a localization entry that nothing in the project uses.
///
/// Two ways of localizing are judged, each where the project uses it:
///
/// - Flutter's localization generator (`flutter gen-l10n`), whose entries
///   are the getters and methods of the localization class it generates
///   from ARB files (see [GeneratedLocalizations]). A result stands at the
///   entry's declaration in the generated class, which the default
///   `assay.exclude` covers: the check places it there all the same.
/// - easy_localization, whose entries are the keys of its JSON translation
///   files (see [TranslationKeys]). A result stands at the key in a
///   translation file.
///
/// Each entry is reported once, not once for each language. A project that
/// uses neither gets no result, and one that uses both is judged for both.
final class UnusedL10n implements CrossFileAnalysis {
  /// Creates the check.
  const UnusedL10n();

  @override
  CrossFileCheck get check => CrossFileCheck.unusedL10n;

  @override
  List<CrossFileFinding> findingsIn(ProjectFacts project) => [
    ...GeneratedLocalizations(project).findings(),
    ...TranslationKeys(project).findings(),
  ];
}
