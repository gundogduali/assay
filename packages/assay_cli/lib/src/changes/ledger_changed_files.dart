import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/ledger/session_ledger.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:path/path.dart' as p;

/// The changed files of a project that is in no repository, with what is
/// known of how they looked before: the answers of the session ledger
///.
///
/// The change under judgement is every file the agent touched in the
/// session and that still exists. The ledger kept no content, so the
/// before-state of a touched file is the suppressions it held before the
/// first touch, or that it is not known. The ledger does not see a file
/// that a shell command or another process wrote: such a file is not a
/// changed file here.
///
/// The source answers from the ledger as it was when the source was made,
/// and only reads.
final class LedgerChangedFiles implements ChangedFilesSource {
  /// Creates the source that answers from [ledger], the session ledger of
  /// a session of the project at the directory [projectRoot].
  LedgerChangedFiles(this._projectRoot, this.ledger);

  /// The source for the session [session] of the project at the directory
  /// [projectRoot], read from the per-session store.
  ///
  /// Throws a [SessionStoreException] when the state of the session cannot
  /// be read.
  factory LedgerChangedFiles.of(
    String projectRoot, {
    required String session,
  }) => LedgerChangedFiles(
    projectRoot,
    SessionLedger.of(SessionStore(projectRoot).read(session)),
  );

  final String _projectRoot;

  /// The session ledger the source answers from.
  final SessionLedger ledger;

  @override
  List<String> changedFiles() => [
    for (final file in ledger.files)
      if (FileSystemEntity.isFileSync(_absolute(file.path))) file.path,
  ];

  @override
  List<String> deletedFiles() => [
    for (final file in ledger.files)
      if (!FileSystemEntity.isFileSync(_absolute(file.path))) file.path,
  ];

  /// None: the ledger names the files the agent touched wherever they
  /// are, also inside a repository of their own.
  @override
  List<String> separateRepositoriesWithChanges() => const [];

  /// What the ledger holds of the file at [file] before its first touch.
  /// A file the ledger does not hold was not changed as far as the ledger
  /// knows, so its before-state is the file as it is.
  @override
  BeforeState beforeStateOf(String file) {
    final path = pathInsideProject(file);
    return ledger[path]?.before ?? _asItIs(path);
  }

  /// The baseline mark of the session. A session that was never observed
  /// has none: its before-state is the baseline file as it is, which is
  /// what its mark would be if it were taken now.
  @override
  BeforeState baselineBefore() =>
      ledger.baselineMark?.before ?? _asItIs(Baseline.fileName);

  /// What the configuration mark of the session holds of the options
  /// file, inside the project or outside it: the mark was taken of every
  /// file the configuration was read from. A session that has no mark has
  /// nothing to compare the file with.
  @override
  BeforeState optionsFileBefore(Uri address, {required String? file}) {
    if (file != null) pathInsideProject(file);
    return ledger.configurationMark?.before(address) ??
        const UnknownBeforeState();
  }

  /// The file at [path] as it is now, as a before-state.
  BeforeState _asItIs(String path) {
    try {
      return BeforeText(
        utf8.decode(
          File(_absolute(path)).readAsBytesSync(),
          allowMalformed: true,
        ),
      );
    } on FileSystemException {
      return const NoBeforeState();
    }
  }

  String _absolute(String path) =>
      p.joinAll([_projectRoot, ...p.posix.split(path)]);
}
