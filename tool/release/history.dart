/// What the provenance check reads of the history of the repository, where
/// it is asked to: the message of every commit, the name and the message
/// of every ref, and every path any commit holds.
///
/// It reads what git has: a clone that is shallow holds only part of the
/// history, so CI fetches all of it for the step that runs this.
library;

import 'dart:io';

import 'provenance.dart';

/// The history of a repository as the provenance check reads it.
typedef History = ({
  Map<String, String> messages,
  List<String> refs,
  Set<String> paths,
});

/// The history of every ref of the repository at [root]: the message of
/// each commit and of each annotated tag, by its short object name, the
/// name of each ref, and every path a commit added, changed or removed.
///
/// Throws a [StateError] where git cannot read it, as outside a repository.
History historyOf(String root) {
  final messages = <String, String>{};
  for (final record in _git(root, [
    'log',
    '--all',
    '--format=%h%x1f%B%x1e',
  ]).split('\x1e')) {
    if (record.trim().split('\x1f') case [final commit, final message]) {
      messages['commit ${commit.trim()}'] = message;
    }
  }
  final refs = <String>[];
  for (final line in _git(root, [
    'for-each-ref',
    '--format=%(refname)%1f%(objecttype)%1f%(objectname:short)%1f'
        '%(contents)%1e',
  ]).split('\x1e')) {
    if (line.trim().split('\x1f') case [
      final ref,
      final type,
      final object,
      final text,
    ]) {
      refs.add(ref);
      if (type == 'tag') messages['tag $object'] = text;
    }
  }
  final paths = {
    for (final path in _git(root, [
      'log',
      '--all',
      '--name-only',
      '--format=',
      '-z',
    ]).split(RegExp('[\x00\n]')))
      if (path.isNotEmpty) path,
  };
  return (messages: messages, refs: refs, paths: paths);
}

String _git(String root, List<String> arguments) {
  final run = Process.runSync('git', arguments, workingDirectory: root);
  if (run.exitCode != 0) {
    throw StateError(
      'git cannot read the history of $root: ${'${run.stderr}'.trim()}',
    );
  }
  return '${run.stdout}';
}

/// What of [history] holds one of [patterns], each as one line for a
/// person that names the place and the number of the name, and not the
/// name: a ref or a path with every supplied name in it blanked. The paths
/// in [current], which the check of the files reports, are left out.
List<String> historyNamings(
  History history,
  List<RegExp> patterns, {
  required Set<String> current,
}) {
  String shown(String text) => blanked(text, patterns);
  return [
    for (final (index, pattern) in patterns.indexed)
      for (final place in _placesOf(
        history,
        pattern,
        current: current,
        shown: shown,
      ))
        '$place holds name ${index + 1}',
  ];
}

/// The places of [history] that hold [pattern], the paths in [current]
/// left out, each as a person reads it, a ref and a path as [shown] gives
/// them.
List<String> _placesOf(
  History history,
  RegExp pattern, {
  required Set<String> current,
  required String Function(String text) shown,
}) => [
  for (final MapEntry(key: place, value: message) in history.messages.entries)
    if (pattern.hasMatch(message)) 'the message of $place',
  for (final ref in history.refs)
    if (pattern.hasMatch(ref)) 'the ref `${shown(ref)}`',
  for (final path in history.paths)
    if (!current.contains(path) && pattern.hasMatch(path))
      'the path `${shown(path)}` in the history',
];
