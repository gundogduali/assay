import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';

/// The configuration mark of a session: what the configuration of the
/// project was when the session was first observed.
///
/// It is the before-state of the configuration for a project in no
/// repository, where there is no session base to read the options files
/// at. The gate reads the configuration from it and compares the
/// configuration now with that one, so that a change is found whichever
/// way it got into an options file. The mark is taken once, in the write
/// that records the first observation, and never updated.
///
/// It is one entry of the per-session store, and it holds the options
/// files as the configuration reader was given them at that moment: the
/// text of the root options file and of every file the reader asked for
/// with it, each by its address, and for a file that was not there that
/// there was none. The configuration in effect then is what the reader
/// makes of them, like of any other options files.
@immutable
final class ConfigurationMark {
  ConfigurationMark._(Map<String, String?> files)
    : _files = Map.unmodifiable(files);

  /// Takes the mark of [project] now: reads its configuration as every
  /// command does, and keeps what the configuration reader was given.
  ///
  /// It judges nothing. An options file that cannot be read fails nothing
  /// here: the mark says that there was none. [rules] are the rules the
  /// reader checks the configuration against; which files it reads does
  /// not depend on them.
  factory ConfigurationMark.taken(Project project, RuleRegistry rules) {
    final files = <String, String?>{};
    String? given(Uri address) =>
        files['$address'] = project.optionsTextOf(address);
    final root = project.optionsFileAddress;
    // The reader is run for the files it asks for: only it knows which
    // files a configuration is read from.
    readConfiguration(
      optionsFile: root,
      text: given(root) ?? '',
      readIncluded: given,
      rules: rules,
    );
    return ConfigurationMark._(files);
  }

  /// The name of the entry of the per-session store that holds the
  /// configuration mark.
  static const entry = 'configurationMark';

  static const _optionsFiles = 'optionsFiles';

  /// The configuration mark that the per-session store keeps in [state],
  /// the state of a session, or `null` when it keeps none: the session was
  /// never observed, or was first observed by a version of assay that took
  /// no such mark.
  ///
  /// Throws a [SessionStoreException] when the entry is no configuration
  /// mark.
  static ConfigurationMark? of(SessionState state) => switch (state[entry]) {
    null => null,
    {_optionsFiles: final Map<String, Object?> files}
        when files.values.every((text) => text is String?) =>
      ConfigurationMark._(files.cast<String, String?>()),
    _ => throw SessionStoreException(
      'The entry `$entry` of the session `${state.session}` in the '
      'per-session store is not a configuration mark.',
    ),
  };

  /// By the address of each options file the configuration reader asked
  /// for, the text it was given, or `null` where there was no such file.
  final Map<String, String?> _files;

  /// What the options file at [address] held when the session was first
  /// observed: a [BeforeText] with its text, or a [NoBeforeState] where
  /// there was no such file, where it could not be read, and where the
  /// configuration was not read from it.
  BeforeState before(Uri address) => switch (_files['$address']) {
    final text? => BeforeText(text),
    null => const NoBeforeState(),
  };

  /// [state], the state of a session in the per-session store, with this
  /// mark as the configuration mark of the session.
  SessionState storedIn(SessionState state) =>
      state.withEntry(entry, {_optionsFiles: _files});

  @override
  String toString() => 'ConfigurationMark(${_files.length} options files)';
}
