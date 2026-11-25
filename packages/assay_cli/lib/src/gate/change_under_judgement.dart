import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/new_suppressions.dart';
import 'package:assay_cli/src/changes/paths_on_disk.dart';
import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/changed_files_origin.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:path/path.dart' as p;

/// Why the gate does not judge a changed file that it need not judge.
enum _NotJudgedBecause { excluded, notDart, noSource }

/// The paths of a change under judgement as the source of the changed
/// files names them: the changed files, and the files the change took
/// away.
typedef ChangedPaths = ({List<String> changed, List<String> deleted});

/// The changed files of one change under judgement, and where they came
/// from.
final class ChangeUnderJudgement {
  ChangeUnderJudgement._({
    required this.source,
    required this.from,
    required this.warning,
    required this.changed,
    required this.deleted,
    required Map<String, List<String>> namedAs,
    required this.judged,
    required this.couldNotBeJudged,
    required this.excluded,
    required this.notDart,
    required this.withoutSource,
    required this.separateRepositories,
    required this.holdsWhatTheCrossFileChecksRead,
  }) : _namedAs = namedAs;

  /// The changed files of the change under judgement in [project] that
  /// [origin] gives, and which of them the gate judges under
  /// [configuration].
  ///
  /// Throws a `GitFailure` when git does not say what the change is.
  factory ChangeUnderJudgement.of(
    Project project,
    Configuration configuration,
    ChangedFilesOrigin origin,
  ) {
    final (:source, :from, :warning) = origin;
    final sorted = _Sorted(project, configuration);
    final changed = source.changedFiles();
    final deleted = source.deletedFiles();
    changed.forEach(sorted.add);
    return ChangeUnderJudgement._(
      source: source,
      from: from,
      warning: warning,
      changed: changed,
      deleted: deleted,
      namedAs: {...sorted.judged, ...sorted.couldNotBeJudged},
      judged: sorted.judged.keys.toList()..sort(),
      couldNotBeJudged: sorted.couldNotBeJudged.keys.toList()..sort(),
      excluded: sorted.count(_NotJudgedBecause.excluded),
      notDart: sorted.count(_NotJudgedBecause.notDart),
      withoutSource: sorted.count(_NotJudgedBecause.noSource),
      separateRepositories: separateRepositoriesIn(project, source),
      holdsWhatTheCrossFileChecksRead: [...changed, ...deleted].any(
        (path) =>
            _readByTheCrossFileChecks.contains(p.posix.extension(path)) &&
            !project.isInDirectoryWithoutSource(path),
      ),
    );
  }

  /// The submodules and the nested repositories below [project] that hold
  /// a change, as [source] names them, but those in a directory that holds
  /// no source of the project, which hold nothing the gate would judge.
  static List<String> separateRepositoriesIn(
    Project project,
    ChangedFilesSource source,
  ) => [
    for (final path in source.separateRepositoriesWithChanges())
      if (!project.isInDirectoryWithoutSource('$path/file')) path,
  ];

  /// The extensions of the files the cross-file checks read, or whose
  /// change can change what they find: Dart files, those in excluded paths
  /// among them; the pubspecs, which say whether a package is published,
  /// the options files and the options of Flutter's localization
  /// generator; the translation files of easy_localization; and the
  /// template files the generated localization classes are made of.
  static const _readByTheCrossFileChecks = {'.dart', '.yaml', '.json', '.arb'};

  /// Where the changed files came from, which also answers what a file and
  /// the baseline were before the change.
  final ChangedFilesSource source;

  /// [source] in words, as the middle of a sentence.
  final String from;

  /// What to warn the person of, or `null`: that the changed files do not
  /// come from git although the project looks to be in a repository.
  final String? warning;

  /// Every changed file, of whatever kind and wherever it is, by the path
  /// [source] names it by.
  final List<String> changed;

  /// The files the change took away, each by the path [source] names it
  /// by.
  final List<String> deleted;

  /// The paths of the change as [source] names them.
  ChangedPaths get paths => (changed: changed, deleted: deleted);

  /// By the path of a changed file as the file system lists it, the paths
  /// [source] names the file by.
  final Map<String, List<String>> _namedAs;

  /// The changed files the gate judges: the Dart files of the project that
  /// the configuration does not exclude, each by its path relative to the
  /// project root as the file system lists it.
  final List<String> judged;

  /// The changed Dart files that the configuration does not exclude and
  /// that are not among the files assay's engine judges all the same: a
  /// directory above such a file cannot be listed, or a link hides it. No
  /// engine can be run on one, and it fails the gate.
  final List<String> couldNotBeJudged;

  /// How many changed files the configuration excludes.
  final int excluded;

  /// How many changed files are no Dart files.
  final int notDart;

  /// How many changed files are in a directory that holds no file of the
  /// project, such as `.dart_tool/`.
  final int withoutSource;

  /// The submodules and the nested repositories below the project that
  /// hold a change, each by the path of its directory. Nothing in them is
  /// judged, and they change no verdict.
  final List<String> separateRepositories;

  /// Whether the change holds a file that the cross-file checks read: a
  /// Dart file wherever it is, also one the configuration excludes, or a
  /// YAML, JSON or ARB file, changed or deleted. Where it holds none, what
  /// the checks find in the whole project is what they found before the
  /// change, and nothing of it is the change's.
  final bool holdsWhatTheCrossFileChecksRead;

  /// The files the engines judge of the change: the changed files the gate
  /// judges, and those it could not judge, which are not judged with their
  /// reason.
  FilesToJudge get toJudge => FilesToJudge(judged, notJudged: notJudged);

  /// Why each of [couldNotBeJudged] is not judged.
  List<CompileError> get notJudged => [
    for (final file in couldNotBeJudged)
      CompileError.notJudged(
        file: file,
        code: CompileError.fileCouldNotBeJudged,
        message:
            'assay could not judge this file: it is a changed Dart file that '
            'the configuration does not exclude, and it is not among the '
            'files assay finds in the project. A directory above it that '
            'cannot be read can hide it, and so can a link that leads back '
            'into the project.',
      ),
  ];

  /// The before-state of [file], one of [judged] and [couldNotBeJudged]:
  /// what [source] holds of it under one of the paths it names it by.
  BeforeState beforeStateOf(String file) {
    for (final named in _namedAs[file] ?? [file]) {
      final before = source.beforeStateOf(named);
      if (before is! NoBeforeState) return before;
    }
    return const NoBeforeState();
  }

  /// The before-state of each file of [files], as [beforeStateOf] gives
  /// it, by the file: asked of [source] for all of them at once.
  Map<String, BeforeState> beforeStatesOf(List<String> files) {
    final asked = source.beforeStatesOf([
      for (final file in files) ...(_namedAs[file] ?? [file]),
    ]);
    return {
      for (final file in files)
        file: (_namedAs[file] ?? [file])
            .map((named) => asked[named] ?? const NoBeforeState())
            .firstWhere(
              (before) => before is! NoBeforeState,
              orElse: () => const NoBeforeState(),
            ),
    };
  }

  /// The new suppressions of the change in [project]: the suppressions in
  /// the changed files the gate judges that the before-state of their file
  /// does not hold, and those in the changed files it could not judge.
  ///
  /// They are read from the text of each file, so also from one that does
  /// not compile. The before-state is asked only for a file that holds a
  /// suppression now: no other file can hold a new one.
  List<NewSuppression> newSuppressionsIn(Project project) => [
    for (final file in [...judged, ...couldNotBeJudged])
      if (placedSuppressionsOf(project.textOf(project.absolutePath(file)))
          case final now when now.isNotEmpty)
        ...newSuppressionsOf(file: file, now: now, before: beforeStateOf(file)),
  ];

  /// The configuration of [project] as it was before the change under
  /// judgement: what the configuration reader makes of the options files
  /// as [source] holds them. It is read for the rules [rules].
  ///
  /// The reader is given the root options file and every file it asks for
  /// as [source] says the file was before the change: its text, or that
  /// there was no such file. A file of which [source] holds nothing is
  /// given as it is now. So it is for a file outside the repository where
  /// the changed files come from git, such as the preset of a package,
  /// and for every file of a mark that has no configuration mark.
  ///
  /// It is `null` where the root options file was there before the change
  /// and could not be read, such as one that is not text in UTF-8.
  /// The reader made a configuration error of that file then, and nothing
  /// is known of what it was meant to hold: there is no configuration to
  /// compare the one of now with, and it is never taken for the
  /// configuration of an empty file, which every setting of now would be
  /// a change against.
  ///
  /// Throws a `GitFailure` when git does not say what a file held.
  Configuration? configurationBefore(Project project, RuleRegistry rules) {
    BeforeState before(Uri address) {
      final path = project.pathOf(address);
      // The path leads out of the project for a file outside it.
      final file = path == null ? null : project.relativePath(path);
      return source.optionsFileBefore(address, file: file);
    }

    final root = project.optionsFileAddress;
    final text = switch (before(root)) {
      BeforeText(:final text) => text,
      // A project with no root options file is read as one with an empty
      // file, before the change as now.
      NoBeforeState() => '',
      UnreadableBeforeState() => null,
      UnknownBeforeState() => project.rootOptionsText,
    };
    if (text == null) return null;
    return readConfiguration(
      optionsFile: root,
      text: text,
      // An included file that could not be read is one the reader is told
      // nothing of, like one that was not there.
      readIncluded: (address) => switch (before(address)) {
        BeforeText(:final text) => text,
        NoBeforeState() || UnreadableBeforeState() => null,
        UnknownBeforeState() => project.optionsTextOf(address),
      },
      rules: rules,
    );
  }

  /// What a person is told of the changed files once the gate has decided
  /// with [result]: where they came from, how many there are, and how many
  /// of them are judged and not judged.
  ///
  /// The counts are those of [result], under the names the first line of
  /// its report uses: a changed file is one the
  /// gate keeps, a Dart file that the configuration does not exclude, and
  /// it is judged, or not judged because it does not compile or could not
  /// be judged. What else the change holds is named after them, each file
  /// by what it is. It closes with the [separateRepositories], whose
  /// changes are in none of the counts.
  String noteOf(AssayResult result) {
    final kept = result.files.where((file) => file.changed);
    final judgedNow = kept
        .where((file) => file.status == FileStatus.judged)
        .length;
    final notJudgedNow = kept.length - judgedNow;
    final others = [
      if (excluded > 0) '$excluded that the configuration excludes',
      if (notDart == 1) '1 that is no Dart file',
      if (notDart > 1) '$notDart that are no Dart files',
      if (withoutSource > 0)
        '$withoutSource in a directory that holds no source of the project',
      if (deleted.isNotEmpty) '${deleted.length} that the change deleted',
    ];
    final separate = _separateRepositoriesNote;
    if (kept.isEmpty && others.isEmpty) {
      return 'Changed files: $from. None changed.$separate';
    }
    return 'Changed files: $from. '
        '${ConsoleStyle.count(kept.length, 'changed file')}, $judgedNow '
        'judged${notJudgedNow > 0 ? ', $notJudgedNow not judged' : ''}: the '
        'Dart files that the configuration does not exclude.'
        '${others.isEmpty ? '' : ' The other files of the change: ${others.join(', ')}.'}'
        '$separate';
  }

  /// What a person is told of the [separateRepositories], as a sentence
  /// after a space; nothing where there is none.
  String get _separateRepositoriesNote => switch (separateRepositories) {
    [] => '',
    [final one] =>
      ' Changes in `$one` were not judged because it is a separate '
          'repository.',
    [...final most, final last] =>
      ' Changes in ${most.map((path) => '`$path`').join(', ')} and '
          '`$last` were not judged because each is a separate repository.',
  };
}

/// The changed files of a change, each sorted by what the gate does with
/// it: it judges the file, it could not judge it, or it need not.
final class _Sorted {
  _Sorted(this._project, Configuration configuration)
    : _judgedHere = {
        for (final path in _project.judgedFiles(configuration))
          _project.relativePath(path),
      },
      _exclusions = _project.exclusionsOf(configuration),
      _onDisk = PathsOnDisk(_project.root);

  final Project _project;

  /// What the gate keeps is what assay's engine judges: the store's own
  /// files and whatever else is under `.dart_tool/` are never among them.
  final Set<String> _judgedHere;

  final Exclusions _exclusions;
  final PathsOnDisk _onDisk;

  /// By its path as the file system lists it, each changed file the gate
  /// judges, with the paths the source names it by.
  final Map<String, List<String>> judged = {};

  /// The same for each changed file that should be judged and cannot be.
  final Map<String, List<String>> couldNotBeJudged = {};

  final Map<String, _NotJudgedBecause> _others = {};

  /// Sorts the changed file that the source names [named].
  void add(String named) {
    // A source can spell a path otherwise than the file system does.
    final path = _judgedHere.contains(named)
        ? named
        : _onDisk.of(named) ?? named;
    if (_judgedHere.contains(path)) {
      judged.putIfAbsent(path, () => []).add(named);
      return;
    }
    final why = _whyNotJudged(path, named);
    if (why == null) {
      couldNotBeJudged.putIfAbsent(path, () => []).add(named);
    } else {
      _others[path] = why;
    }
  }

  /// Why the gate need not judge the changed file at [path], which the
  /// source names [named], or `null` when it should judge it.
  _NotJudgedBecause? _whyNotJudged(String path, String named) {
    if (!_isDart(path) && !_isDart(named)) return _NotJudgedBecause.notDart;
    if (_project.isInDirectoryWithoutSource(path)) {
      return _NotJudgedBecause.noSource;
    }
    return _exclusions.excludesFile(_project.absolutePath(path))
        ? _NotJudgedBecause.excluded
        : null;
  }

  /// How many changed files the gate need not judge because of [why].
  int count(_NotJudgedBecause why) =>
      _others.values.where((because) => because == why).length;

  static bool _isDart(String path) => p.posix.extension(path) == '.dart';
}
