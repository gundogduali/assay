import 'package:meta/meta.dart';

/// The change under judgement as a result of the gate names it: where its
/// changed files came from, each changed file with a digest of what it
/// holds now, the files it deleted, and the separate repositories that
/// hold a change.
///
/// What a caller needs to tell one state of a change from another without
/// reading the files again: two judgements of a change whose files hold
/// the same, and that fail in the same way, are of the same state.
@immutable
final class ChangeRecord {
  /// Creates the record of a change of [files], each by its path with the
  /// digest of what it holds or `null`, that deleted [deleted].
  ChangeRecord({
    required this.from,
    required Map<String, String?> files,
    Iterable<String> deleted = const [],
    Iterable<String> separateRepositories = const [],
  }) : files = Map.unmodifiable(files),
       deleted = List.unmodifiable(deleted),
       separateRepositories = List.unmodifiable(separateRepositories);

  /// Where the changed files came from, in words, as the middle of a
  /// sentence.
  final String from;

  /// By the path of each changed file, of whatever kind, as the source of
  /// the changed files names it, the SHA-256 digest of what the file holds
  /// now, in hexadecimal; `null` for a file that could not be read. A file
  /// under a `.dart_tool/` directory is not among them: the tools of Dart,
  /// and assay among them, write there at every run.
  final Map<String, String?> files;

  /// The files the change took away, each by the path the source of the
  /// changed files names it by, without those under `.dart_tool/`.
  final List<String> deleted;

  /// The submodules and the nested repositories below the project that
  /// hold a change, each by the path of its directory. Nothing in them is
  /// judged.
  final List<String> separateRepositories;

  /// Whether every changed file could be read, so that [files] says what
  /// the change holds.
  bool get isWhole => files.values.every((digest) => digest != null);
}

/// What became of the pass of the cross-file checks over the whole project
/// in a run of the gate.
enum CrossFilePassStatus {
  /// The pass ran; a check of it may have failed all the same, which the
  /// notes of the run say.
  ran('ran'),

  /// The pass did not run: no check is on, the configuration is in error,
  /// or the change holds no file the checks read.
  notRun('not_run'),

  /// The pass threw, so no result of a cross-file check is reported.
  failed('failed');

  const CrossFilePassStatus(this.key);

  /// The name of the status in the result schema.
  final String key;
}

/// What a run of the gate says of itself beside what it decided: the
/// change it judged, what became of the cross-file pass, and what the
/// person is told of the run, each as plain text.
@immutable
final class GateRunFacts {
  /// Creates what a run says of itself.
  GateRunFacts({
    this.change,
    this.crossFilePass = CrossFilePassStatus.notRun,
    Iterable<String> notes = const [],
    Iterable<String> warnings = const [],
    Iterable<String> sinceOptions = const [],
    this.askedForDuplication = false,
  }) : notes = List.unmodifiable(notes),
       warnings = List.unmodifiable(warnings),
       sinceOptions = List.unmodifiable(sinceOptions);

  /// What a decision says of itself before the run has added its part.
  static final GateRunFacts none = GateRunFacts();

  /// The change under judgement, or `null`: the run judged the project, or
  /// it cannot be said what the change holds, as where git does not name
  /// its files.
  final ChangeRecord? change;

  /// What became of the cross-file pass.
  final CrossFilePassStatus crossFilePass;

  /// What a person is told of the run besides its result, each a sentence
  /// or two: where the changed files came from, what is not known, what
  /// kept the cross-file checks from running or from running whole.
  final List<String> notes;

  /// What the person is warned of, each one line. A warning changes no
  /// verdict.
  final List<String> warnings;

  /// These facts with [more] after their warnings.
  GateRunFacts warning(Iterable<String> more) => GateRunFacts(
    change: change,
    crossFilePass: crossFilePass,
    notes: notes,
    warnings: [...warnings, ...more],
    sinceOptions: sinceOptions,
    askedForDuplication: askedForDuplication,
  );

  /// The options that said what the change is the change since, each word
  /// as it was given, such as `--since` and the path of a mark file; none
  /// for a change since the commit that is checked out and for the project
  /// judgement. What a
  /// person is told to run again repeats them.
  final List<String> sinceOptions;

  /// Whether the run was asked to judge the duplicated code
  /// (`--duplication`), which what a person is told to run again repeats.
  final bool askedForDuplication;
}
