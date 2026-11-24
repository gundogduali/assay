/// What the file system of Windows refuses for a moment, while another
/// process has a file open, and the retry that waits that moment out.
///
/// Windows does not let a file that another process has open be moved
/// over or removed, and does not let a file be opened while it is being
/// moved or removed, or read where another process holds its lock. Each
/// lasts as long as the other process keeps the file open: for a command
/// of the agent plugin, the moment of a read or a write. Other systems
/// refuse none of these.
library;

import 'dart:io';

/// How long an operation on a file that another process has open is tried
/// again before its failure is thrown.
const inUseRetry = Duration(seconds: 2);

/// The time between two tries.
const _pause = Duration(milliseconds: 2);

/// The codes of the failures of Windows that another process causes while
/// it has the file open: access denied, which a move over an open file and
/// the opening of a file that is being removed give; a sharing violation;
/// and a lock violation.
const _inUseCodes = {5, 32, 33};

/// Writes [text] to [file] whole: into a new file beside it, named after
/// this process, which is then moved over it. A reader finds what [file]
/// held before or [text], and never a part of it. A move that Windows
/// refuses while a reader has [file] open is tried again, see
/// [unlessInUse]; where the move fails, the new file is removed and the
/// failure is thrown.
void writeWhole(File file, String text) {
  final written = File('${file.path}.$pid.new')
    ..writeAsStringSync(text, flush: true);
  try {
    unlessInUse(() => written.renameSync(file.path));
  } on FileSystemException {
    written.deleteSync();
    rethrow;
  }
}

/// What [operation] gives, tried again for up to [inUseRetry] while it
/// fails on Windows because another process has the file open. Any other
/// failure, and one that lasts longer, is thrown. On other systems it is
/// tried once.
T unlessInUse<T>(T Function() operation) {
  final waited = Stopwatch()..start();
  while (true) {
    try {
      return operation();
    } on FileSystemException catch (failure) {
      if (!_isInUse(failure) || waited.elapsed > inUseRetry) rethrow;
    }
    sleep(_pause);
  }
}

/// Whether [failure] is one that another process causes on Windows by
/// having the file open.
bool _isInUse(FileSystemException failure) =>
    Platform.isWindows && _inUseCodes.contains(failure.osError?.errorCode);
