import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/src/ledger/session_ledger.dart';
import 'package:assay_agent/src/paths.dart';

/// The list of the changes of a session in a project that is in no
/// repository, as `assay gate --changes` reads it: every file the agent
/// touched in the session, by its path relative to the project root, with
/// what it was before the first touch.
///
/// Git cannot say what changed there, and the session ledger is what says
/// it instead. Whether a listed file is changed or deleted is what assay
/// finds on disk. The ledger does not see a file that a shell command or
/// another process wrote: such a file is not in the list.
///
/// A file the ledger kept no text of, as it keeps none of a file that is
/// no Dart source, is listed with a before-state that is not known: a
/// suppression stands in Dart source only, and the options files and the
/// baseline as they were are in the mark.
Map<String, Object?> ledgerChanges(SessionLedger ledger) => {
  'changed': [
    for (final file in ledger.files)
      {
        'path': file.path,
        'before': switch (file.before) {
          NoBeforeState() => const {'absent': true},
          BeforeText(:final text) => {'text': text},
          UnknownBeforeState() || BeforeNotKept() => const {'unknown': true},
        },
      },
  ],
};

/// Whether the mark in the file at [mark], a path relative to the project
/// root [projectRoot] with forward slashes, was taken in no repository:
/// git then cannot say what changed since, and the gate is handed the
/// list of changes from the session ledger.
///
/// The format of a mark is assay's own, and the plugin reads one thing of
/// it, which assay writes at its top level for its callers: whether the
/// project was in a repository. A mark that does not say is taken as one
/// taken in a repository, and assay tells what is wrong with it.
bool takenInNoRepository(String projectRoot, String mark) {
  try {
    final json = jsonDecode(
      File(projectPath(projectRoot, mark)).readAsStringSync(),
    );
    return switch (json) {
      {'repository': false} => true,
      _ => false,
    };
  } on FileSystemException {
    return false;
  } on FormatException {
    return false;
  }
}
