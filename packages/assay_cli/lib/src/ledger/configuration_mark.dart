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
/// there was none. Of a root options file that was there and could not be
/// read it holds that it could not, which is not the same: the reader made
/// a configuration error of it, and no empty configuration. The
/// configuration in effect then is what the reader makes of them, like of
/// any other options files.
@immutable
final class ConfigurationMark {
  ConfigurationMark._(
    Map<String, String?> files, {
    Iterable<String> unreadable = const [],
  }) : _files = Map.unmodifiable(files),
       _unreadable = Set.unmodifiable(unreadable);

  /// Takes the mark of [project] now: reads its configuration as every
  /// command does, and keeps what the configuration reader was given.
  ///
  /// It judges nothing. An options file that cannot be read fails nothing
  /// here: the mark says of the root options file that it could not be
  /// read, and of an included one that there was none, as the reader is
  /// told of each. [rules] are the rules the reader checks the
  /// configuration against; which files it reads does not depend on them.
  factory ConfigurationMark.taken(Project project, RuleRegistry rules) {
    final files = <String, String?>{};
    String? given(Uri address) =>
        files['$address'] = project.optionsTextOf(address);
    final root = project.optionsFileAddress;
    // No text where the file is there and cannot be read, and the empty
    // text where there is none.
    final text = project.rootOptionsText;
    given(root);
    // The reader is run for the files it asks for: only it knows which
    // files a configuration is read from.
    readConfiguration(
      optionsFile: root,
      text: text,
      readIncluded: given,
      rules: rules,
    );
    return ConfigurationMark._(files, unreadable: [if (text == null) '$root']);
  }

  /// The name of the entry of the per-session store that holds the
  /// configuration mark.
  static const entry = 'configurationMark';

  static const _optionsFiles = 'optionsFiles';

  /// The key of the addresses of the files that could not be read. It is
  /// stored only where there is one, so a mark without it says that every
  /// file was read or was not there.
  static const _unreadableFiles = 'unreadable';

  /// The configuration mark that the per-session store keeps in [state],
  /// the state of a session, or `null` when it keeps none: the session was
  /// never observed, or was first observed by a version of assay that took
  /// no such mark.
  ///
  /// Throws a [SessionStoreException] when the entry is no configuration
  /// mark.
  static ConfigurationMark? of(SessionState state) => switch (state[entry]) {
    null => null,
    {_optionsFiles: final Map<String, Object?> files} && final mark
        when files.values.every((text) => text is String?) =>
      ConfigurationMark._(
        files.cast<String, String?>(),
        unreadable: switch (mark[_unreadableFiles]) {
          final List<Object?> addresses => addresses.whereType<String>(),
          _ => const [],
        },
      ),
    _ => throw SessionStoreException(
      'The entry `$entry` of the session `${state.session}` in the '
      'per-session store is not a configuration mark.',
    ),
  };

  /// By the address of each options file the configuration reader asked
  /// for, the text it was given, or `null` where there was no such file.
  final Map<String, String?> _files;

  /// The addresses of the options files that were there and could not be
  /// read: the root options file, or none.
  final Set<String> _unreadable;

  /// What the options file at [address] held when the session was first
  /// observed: a [BeforeText] with its text; an [UnreadableBeforeState]
  /// where it is the root options file and could not be read; or a
  /// [NoBeforeState] where there was no such file, where an included file
  /// could not be read, and where the configuration was not read from it.
  BeforeState before(Uri address) => switch (_files['$address']) {
    final text? => BeforeText(text),
    null when _unreadable.contains('$address') => const UnreadableBeforeState(),
    null => const NoBeforeState(),
  };

  /// [state], the state of a session in the per-session store, with this
  /// mark as the configuration mark of the session.
  SessionState storedIn(SessionState state) => state.withEntry(entry, {
    _optionsFiles: _files,
    if (_unreadable.isNotEmpty) _unreadableFiles: _unreadable.toList(),
  });

  @override
  String toString() => 'ConfigurationMark(${_files.length} options files)';
}
