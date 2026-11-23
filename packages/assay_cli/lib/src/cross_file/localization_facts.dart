import 'package:assay/assay.dart';
import 'package:meta/meta.dart';

/// An entry of a localization class that Flutter's localization generator
/// wrote: a getter or a method of the class that gives a message, one for
/// each key of the template ARB file.
@immutable
final class LocalizationEntryFact {
  /// Creates the entry named [name], known by [key], whose name stands at
  /// [range].
  const LocalizationEntryFact({
    required this.key,
    required this.name,
    required this.range,
  });

  /// The key by which every file of the project knows the entry.
  final String key;

  /// The entry's name, which is its key in the ARB files.
  final String name;

  /// Where the entry's name stands in the file of the class.
  final ViolationRange range;
}

/// A localization class that Flutter's localization generator wrote: the
/// abstract base class an application looks its messages up through, as
/// `AppLocalizations.of(context)` gives it, with its entries.
@immutable
final class LocalizationClassFact {
  /// Creates the class known by [key], named [name], with [entries].
  const LocalizationClassFact({
    required this.key,
    required this.name,
    required this.entries,
  });

  /// The key by which every file of the project knows the class.
  final String key;

  /// The class's name.
  final String name;

  /// The entries of the class, in source order.
  final List<LocalizationEntryFact> entries;
}

/// Where an application sets up easy_localization: a widget
/// `EasyLocalization` that the code creates, with what its arguments say
/// as far as they are constant.
@immutable
final class TranslationSetupFact {
  /// Creates the setup whose translation files are under [path], with the
  /// locales [fallbackLocale] and [startLocale].
  const TranslationSetupFact({
    required this.path,
    this.fallbackLocale,
    this.startLocale,
  });

  /// The `path` argument, the directory of the translation files relative
  /// to the root of the package, or `null` where it is not a constant.
  final String? path;

  /// The `fallbackLocale` argument as a translation file names it, such as
  /// `en` or `en-US`, or `null` where there is none or it is not written
  /// as a locale with constant codes.
  final String? fallbackLocale;

  /// The `startLocale` argument as a translation file names it, or `null`.
  final String? startLocale;
}

/// What the cross-file pass keeps of one Dart file for `unused_l10n`: the
/// localization classes it declares, the strings it holds, and where it
/// sets up easy_localization.
@immutable
final class LocalizationFacts {
  /// Creates the facts of a file.
  const LocalizationFacts({
    this.classes = const [],
    this.subtypes = const {},
    this.strings = const {},
    this.patterns = const [],
    this.setups = const [],
    this.keyConstants = const {},
    this.isTranslationKeysOutput = false,
  });

  /// The localization classes of Flutter's localization generator that the
  /// file declares.
  final List<LocalizationClassFact> classes;

  /// For each type the file declares that has such a localization class
  /// among its supertypes, as a per-language class of the generator has,
  /// the key of the type and the key of that class.
  final Map<String, String> subtypes;

  /// The value of every string literal of the file without interpolations
  /// and outside its directives; none in a file that the generator of
  /// easy_localization wrote.
  final Set<String> strings;

  /// The constant parts of each string with interpolations of the file
  /// that reads like a translation key built of parts, in order: the text
  /// before the first interpolation, between each two, and after the last.
  final List<List<String>> patterns;

  /// Where the file sets up easy_localization.
  final List<TranslationSetupFact> setups;

  /// In a file that the generator of easy_localization wrote, the value of
  /// each constant of its keys class (`LocaleKeys`) by the key of the
  /// constant.
  final Map<String, String> keyConstants;

  /// Whether the generator of easy_localization wrote the file, as its
  /// first comment says.
  final bool isTranslationKeysOutput;
}
