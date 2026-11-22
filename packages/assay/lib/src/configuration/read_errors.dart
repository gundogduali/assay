import 'package:assay/src/configuration/configuration_error.dart';

/// The configuration errors that one read of a configuration found so far,
/// and whether the `include:` chain of the read is complete.
final class ReadErrors {
  final List<ConfigurationError> _found = [];

  bool _chainIsIncomplete = false;

  /// The errors found so far, in the order they were found.
  List<ConfigurationError> get found => List.unmodifiable(_found);

  /// Whether a file of the `include:` chain could not be read, so that what
  /// it sets is unknown.
  bool get chainIsIncomplete => _chainIsIncomplete;

  /// Reports an error, once: a file that the chain reaches by two ways is
  /// applied twice, as the analyzer applies it.
  void report(
    ConfigurationErrorKind kind,
    Uri file,
    String? key,
    String message,
  ) {
    final isKnown = _found.any(
      (error) => error.kind == kind && error.file == file && error.key == key,
    );
    if (isKnown) return;
    _found.add(
      ConfigurationError(kind: kind, file: file, key: key, message: message),
    );
  }

  /// Reports an error that leaves the `include:` chain incomplete: what a
  /// file of it sets is unknown from here on.
  void reportIncomplete(
    ConfigurationErrorKind kind,
    Uri file,
    String? key,
    String message,
  ) {
    _chainIsIncomplete = true;
    report(kind, file, key, message);
  }

  /// Reports that [file] is no options file, as [message] says.
  void unreadable(Uri file, String message) => reportIncomplete(
    ConfigurationErrorKind.invalidOptionsFile,
    file,
    null,
    message,
  );

  /// Reports that an `include:` of [file] cannot be followed, as [message]
  /// says.
  void invalidInclude(Uri file, String message) => reportIncomplete(
    ConfigurationErrorKind.invalidInclude,
    file,
    'include',
    message,
  );

  /// Reports that the value at [key] of [file] is not [expected].
  void wrongType(Uri file, String key, String expected) => report(
    ConfigurationErrorKind.wrongType,
    file,
    key,
    'The value has the wrong type: expected $expected.',
  );
}
