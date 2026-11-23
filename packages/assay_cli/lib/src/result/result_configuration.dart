import 'package:meta/meta.dart';

/// One configuration error, as a result names it.
@immutable
final class ResultConfigurationError {
  /// Creates the record of a configuration error.
  const ResultConfigurationError({
    required this.file,
    required this.key,
    required this.message,
  });

  /// The options file the entry in error is written in: its path relative to
  /// the project root, with forward slashes, or its address when the file is
  /// outside the project.
  final String file;

  /// The key of the entry, its parts joined by dots, such as
  /// `assay.rules.avoid_dynamic.enabled`. `null` when the file as a whole is
  /// in error.
  final String? key;

  /// What is wrong and what to do about it, in one line.
  final String message;
}

/// The configuration a judgement was made under, as a result names it.
@immutable
final class ResultConfiguration {
  /// Creates the record of a configuration. Its lists are kept in the order
  /// given.
  ResultConfiguration({
    required this.optionsFile,
    required this.preset,
    required this.presetIsDevelopmentVariant,
    required Iterable<String> rulesOn,
    required Iterable<String> rulesOff,
    required Iterable<ResultConfigurationError> errors,
    this.packagesNotFetched = false,
  }) : rulesOn = List.unmodifiable(rulesOn),
       rulesOff = List.unmodifiable(rulesOff),
       errors = List.unmodifiable(errors);

  /// The project's root options file, relative to the project root.
  final String optionsFile;

  /// The name of the adopted preset, or `null` when the rule map in effect is
  /// not one of a preset.
  final String? preset;

  /// Whether the adopted preset is the development variant of [preset].
  /// The result schema does not carry it; the console reporter says it.
  final bool presetIsDevelopmentVariant;

  /// The names of the rules that are on. The result schema does not carry
  /// them; the console reporter counts them.
  final List<String> rulesOn;

  /// The names of the rules that the project switched off.
  final List<String> rulesOff;

  /// Every configuration error. When there is one, nothing is judged.
  final List<ResultConfigurationError> errors;

  /// Whether the configuration is in error because the packages of the
  /// project are not fetched (see [packagesNotFetched] of the engine), so
  /// that what is to be done is to fetch them. The result schema does not
  /// carry it; the console reporter says it.
  final bool packagesNotFetched;
}
