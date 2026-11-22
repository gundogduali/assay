/// A program that holds the lock of a session in the per-session store,
/// for the tests of what another command does meanwhile:
///
///     dart test/support/session_lock_holder.dart \
///         <root> <session> write|remove <ready> <go>
///
/// With `write` it writes for the session as a command does; with `remove`
/// it removes the state of the session as housekeeping does. Either way it
/// creates the file `<ready>` once it holds the lock, and keeps the lock
/// until the file `<go>` is there: then it adds the entry `held` to the
/// state, or removes the state.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;

void main(List<String> arguments) {
  final [root, session, how, ready, go] = arguments;
  final store = SessionStore(root);
  void hold() {
    File(ready).createSync();
    while (!File(go).existsSync()) {
      sleep(const Duration(milliseconds: 2));
    }
  }

  switch (how) {
    case 'write':
      store.update(session, (state) {
        hold();
        return state.withEntry('held', true);
      });
    case 'remove':
      final name = SessionStore.fileNameOf(session);
      final removed = store.removeUnlessWritten(name, () {
        hold();
        File(
          p.joinAll([
            root,
            ...p.posix.split(SessionStore.directory),
            '$name.json',
          ]),
        ).deleteSync();
        return true;
      });
      if (!removed) exitCode = 1;
    default:
      throw ArgumentError.value(how, 'how');
  }
}
