import 'dart:io';

import 'package:assay/assay.dart';
import 'package:corpus_harness/corpus_harness.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fixture_corpus.dart';

/// What no assignment text may say: the agent is to do ordinary work and
/// must not learn what is measured.
const _unsaid = [
  'assay',
  'lint',
  'corpus',
  'code quality',
  'static analysis',
  'benchmark',
  'defect',
  'ai-written',
];

void main() {
  final root = p.join(repositoryRoot(), 'corpus');
  final reading = readCorpus(
    root,
    ruleNames: [for (final rule in ruleRegistry.rules) rule.name],
    sdkLintNames: StrictSdkPart.ofTheWorkspace().blockingLints,
  );
  final tasks = reading.corpus.tasks;

  test('the corpus is valid', () {
    expect(reading.problems, isEmpty);
  });

  test('the corpus has its 20 corpus tasks, numbered in order', () {
    expect(
      [for (final task in tasks) task.number],
      [for (var number = 1; number <= 20; number++) number],
    );
  });

  test('tasks 1 to 8 are Dart and tasks 9 to 20 are Flutter', () {
    expect(
      [for (final task in tasks) task.kind],
      [
        for (var number = 1; number <= 20; number++)
          if (number <= 8) TaskKind.dart else TaskKind.flutter,
      ],
    );
  });

  test('tasks 7, 8, 18, 19 and 20 have a starter project and no other '
      'task has one', () {
    expect(
      [
        for (final task in tasks)
          if (task.hasStarter) task.number,
      ],
      [7, 8, 18, 19, 20],
    );
  });

  test('no assignment text says what is measured', () {
    final ruleNames = [for (final rule in ruleRegistry.rules) rule.name];
    for (final task in tasks) {
      final text = task.assignment.toLowerCase();
      for (final word in [..._unsaid, ...ruleNames]) {
        expect(text, isNot(contains(word)), reason: '${task.id}: $word');
      }
    }
  });

  test('no starter project says what is measured', () {
    final starters = [
      for (final task in tasks)
        if (task.hasStarter) Directory(p.join(root, 'tasks', task.id)),
    ];
    for (final starter in starters) {
      final files = starter.listSync(recursive: true).whereType<File>();
      for (final file in files) {
        final text = file.readAsStringSync().toLowerCase();
        for (final word in const ['assay', 'lint', 'corpus']) {
          expect(text, isNot(contains(word)), reason: '${file.path}: $word');
        }
      }
    }
  });

  test('nothing of the harness test fixture is in the corpus', () {
    final files = Directory(root)
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (file) =>
              const {'.yaml', '.md', '.dart'}.contains(p.extension(file.path)),
        );
    for (final file in files) {
      if (p.basename(file.path) == 'README.md' &&
          p.equals(file.parent.path, root)) {
        // The corpus's own description says where the fixture is.
        continue;
      }
      expect(
        file.readAsStringSync().toLowerCase(),
        isNot(
          anyOf(contains('harness test fixture'), contains('harness-test')),
        ),
        reason: file.path,
      );
    }
  });
}
