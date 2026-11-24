/// A program that writes to the per-session store, for the test of
/// commands that write at the same time:
///
///     dart test/support/session_store_writer.dart \
///         <root> <session> <name> <count> <ready> <go>
///
/// It creates the file `<ready>` when it runs, waits for the file `<go>`,
/// and then adds `<name>-0` to `<name>-<count - 1>`, one with each write,
/// to the list in the entry `items` of the session. Each write takes a
/// moment between reading and replacing, so that the writes of several
/// such programs fall into one another.
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';

void main(List<String> arguments) {
  final [root, session, name, count, ready, go] = arguments;
  final store = SessionStore(root);
  File(ready).createSync();
  while (!File(go).existsSync()) {
    sleep(const Duration(milliseconds: 2));
  }
  for (var index = 0; index < int.parse(count); index++) {
    store.update(session, (state) {
      sleep(const Duration(milliseconds: 1));
      return state.withEntry('items', [
        ...switch (state['items']) {
          final List<Object?> items => items,
          _ => const <Object?>[],
        },
        '$name-$index',
      ]);
    });
  }
}
