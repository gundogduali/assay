import 'dart:io';

import 'package:path/path.dart' as p;

/// Ends the process [pid] with every process it started, directly or
/// through a process it started: its process tree.
///
/// A program that is ended alone leaves behind what it started. The
/// standard analysis command starts an analysis server, which starts
/// further processes; when only the command is ended they run on, with no
/// one to read what they report.
///
/// On macOS and Linux the tree is found in the process table of the
/// operating system, by the parent each process names. Every process of
/// the tree is stopped first, which keeps it from starting another one,
/// and the table is read again until it names no process of the tree that
/// is not stopped. Then each is ended with the signal no process can
/// ignore. A process whose parent has ended names another parent and is in
/// no tree any more, which is why none is ended before all are found.
///
/// On Windows the tree is ended by the program `taskkill` of the operating
/// system, with its options `/T` and `/F`.
///
/// Where the process table cannot be read, or `taskkill` cannot be run,
/// the process [pid] alone is ended.
void endProcessTree(int pid) {
  if (Platform.isWindows) {
    try {
      Process.runSync('taskkill', ['/PID', '$pid', '/T', '/F']);
    } on ProcessException {
      Process.killPid(pid, ProcessSignal.sigkill);
    }
    return;
  }
  final stopped = <int>{};
  var tree = {pid};
  while (!stopped.containsAll(tree)) {
    for (final process in tree.difference(stopped)) {
      Process.killPid(process, ProcessSignal.sigstop);
      stopped.add(process);
    }
    tree = _treeOf(pid, _parents() ?? const {});
  }
  for (final process in stopped) {
    Process.killPid(process, ProcessSignal.sigkill);
  }
}

/// The process [root] and every process below it, by the parent that each
/// process names in [parents].
Set<int> _treeOf(int root, Map<int, int> parents) {
  final children = <int, List<int>>{};
  for (final MapEntry(key: process, value: parent) in parents.entries) {
    children.putIfAbsent(parent, () => []).add(process);
  }
  final tree = {root};
  final toVisit = [root];
  while (toVisit.isNotEmpty) {
    for (final child in children[toVisit.removeLast()] ?? const <int>[]) {
      if (tree.add(child)) toVisit.add(child);
    }
  }
  return tree;
}

/// By the identifier of each process that runs, the identifier of its
/// parent; or `null` when the process table cannot be read.
///
/// Linux keeps the table as files, which are read as they are. Elsewhere
/// the program `ps` writes it.
Map<int, int>? _parents() {
  if (File('/proc/self/stat').existsSync()) {
    try {
      return {
        for (final entry in Directory('/proc').listSync(followLinks: false))
          if (int.tryParse(p.basename(entry.path)) case final pid?)
            if (_parentIn(p.join(entry.path, 'stat')) case final parent?)
              pid: parent,
      };
    } on FileSystemException {
      return null;
    }
  }
  final ProcessResult listed;
  try {
    listed = Process.runSync('ps', ['-A', '-o', 'pid=,ppid=']);
  } on ProcessException {
    return null;
  }
  if (listed.exitCode != 0) return null;
  final parents = <int, int>{};
  for (final line in '${listed.stdout}'.split('\n')) {
    final numbers = line.trim().split(RegExp(r'\s+')).map(int.tryParse);
    if (numbers.toList() case [final pid?, final parent?]) {
      parents[pid] = parent;
    }
  }
  return parents;
}

/// The parent that the file [stat] of the process table of Linux names, or
/// `null` for a process that has ended by now.
///
/// The file holds the identifier of the process, its name in brackets, its
/// state and then its parent. The name can hold a bracket and a space, so
/// what follows the last closing bracket is read.
int? _parentIn(String stat) {
  final String content;
  try {
    content = File(stat).readAsStringSync();
  } on FileSystemException {
    return null;
  }
  final fields = content
      .substring(content.lastIndexOf(')') + 1)
      .trim()
      .split(' ');
  return fields.length < 2 ? null : int.tryParse(fields[1]);
}
