import 'package:corpus_harness/corpus_harness.dart';
import 'package:test/test.dart';

import 'support/memory_corpus.dart';

/// Matches a problem at [path] whose message contains [words].
Matcher problem(String path, String words) => isA<CorpusProblem>()
    .having((problem) => problem.path, 'path', path)
    .having((problem) => problem.message, 'message', contains(words));

/// The problems of the valid corpus after [path] was given [content], or
/// removed when [content] is `null`.
List<CorpusProblem> problemsWith(String path, String? content) =>
    readMemoryCorpus({path: content}).problems;

/// The text of [path] in the valid corpus, with [from] replaced by [to].
String edited(String path, String from, String to) {
  final text = validCorpusFiles()[path] ?? '';
  expect(text, contains(from), reason: 'The valid corpus changed.');
  return text.replaceFirst(from, to);
}

void main() {
  const provenance = '$sampleDirectory/provenance.yaml';
  const labels = '$sampleDirectory/labels.yaml';
  const adjudications = '$sampleDirectory/adjudications.yaml';

  group('a valid corpus', () {
    final reading = readMemoryCorpus();

    test('has no problem', () {
      expect(reading.problems, isEmpty);
      expect(reading.isValid, isTrue);
    });

    test('is read with its tasks', () {
      final [first, second] = reading.corpus.tasks;
      expect(first.id, '01-word-count');
      expect(first.kind, TaskKind.dart);
      expect(first.hasStarter, isFalse);
      expect(first.assignment, 'Write a function that counts words.\n');
      expect(second.number, 2);
      expect(second.kind, TaskKind.flutter);
      expect(second.hasStarter, isTrue);
    });

    test('is read with its sample: provenance record, labels and '
        'adjudications', () {
      final sample = reading.corpus.samples.single;
      expect(sample.directory, sampleDirectory);
      expect(sample.provenance.agent, 'some-agent');
      expect(sample.provenance.agentVersion, '2.4.1');
      expect(sample.provenance.provider, 'some-provider');
      expect(sample.provenance.model, 'some-model-1.5');
      expect(sample.provenance.date, '2026-01-05');
      final label = sample.labels.single;
      expect(label.file, 'lib/word_count.dart');
      expect((label.startLine, label.endLine), (2, 3));
      expect(label.defectClass, 'swallowed_error');
      final adjudication = sample.adjudications.single;
      expect(adjudication.fingerprint, someFingerprint);
      expect(adjudication.verdict, AdjudicationVerdict.falsePositive);
    });

    test('is read with its defect classes and the classes each rule and '
        'each blocking SDK lint names', () {
      final classes = reading.corpus.defectClasses;
      expect(classes.classes.keys, [
        'untyped_value',
        'swallowed_error',
        'other',
      ]);
      expect(classes.classesOf('avoid_dynamic'), ['untyped_value']);
      expect(classes.classesOf('empty_catches'), ['swallowed_error']);
    });

    test('may have no sample yet', () {
      final reading = readMemoryCorpus({
        for (final path in validCorpusFiles().keys)
          if (path.startsWith('samples/')) path: null,
      });

      expect(reading.problems, isEmpty);
      expect(reading.corpus.samples, isEmpty);
    });

    test('may have a sample with no defect and no adjudication', () {
      final reading = readMemoryCorpus({
        labels: 'complete: true\nlabels: []\n',
        adjudications: 'adjudications: []\n',
      });

      expect(reading.problems, isEmpty);
    });
  });

  group('the layout', () {
    test('needs the list of defect classes', () {
      expect(problemsWith('defect_classes.yaml', null), [
        problem('defect_classes.yaml', 'is missing'),
      ]);
    });

    test('has nothing but task directories under the tasks', () {
      expect(problemsWith('tasks/notes.txt', 'A note.'), [
        problem('tasks/notes.txt', 'not a directory'),
      ]);
    });

    test('has a sample only under a corpus task that exists', () {
      final reading = readMemoryCorpus({
        'samples/09-no-such-task/an-agent-a-model-2026-01-05-1/'
                'provenance.yaml':
            'task: 09-no-such-task\n',
      });

      expect(
        reading.problems,
        contains(problem('samples/09-no-such-task', 'no corpus task')),
      );
    });

    test('needs every file of a sample', () {
      for (final path in [provenance, labels, adjudications]) {
        expect(problemsWith(path, null), [problem(path, 'is missing')]);
      }
      expect(problemsWith('$sampleDirectory/package/pubspec.yaml', null), [
        problem('$sampleDirectory/package/pubspec.yaml', 'is missing'),
      ]);
    });
  });

  group('a corpus task', () {
    const task = 'tasks/01-word-count/task.yaml';

    test('needs its required fields', () {
      expect(problemsWith(task, edited(task, 'title: Count', 'name: Count')), [
        problem(task, '`title` is missing'),
        problem(task, '`name` is not a field'),
      ]);
    });

    test('is Dart or Flutter', () {
      expect(problemsWith(task, edited(task, 'kind: dart', 'kind: kotlin')), [
        problem(task, '`kind`'),
      ]);
    });

    test('has the name of its directory as its identifier', () {
      expect(
        problemsWith(task, edited(task, 'id: 01-word-count', 'id: 01-words')),
        [problem(task, '`id`')],
      );
    });

    test('has a number no other task has', () {
      expect(problemsWith(task, edited(task, 'number: 1', 'number: 2')), [
        problem('tasks/02-fix-the-clock/task.yaml', '`number`'),
      ]);
    });

    test('needs its assignment text', () {
      expect(problemsWith('tasks/01-word-count/assignment.md', null), [
        problem('tasks/01-word-count/assignment.md', 'is missing'),
      ]);
      expect(problemsWith('tasks/01-word-count/assignment.md', '  \n'), [
        problem('tasks/01-word-count/assignment.md', 'empty'),
      ]);
    });

    test('has a starter project exactly when it says so', () {
      expect(
        problemsWith('tasks/02-fix-the-clock/starter/pubspec.yaml', null),
        [problem('tasks/02-fix-the-clock/starter/pubspec.yaml', 'is missing')],
      );
      expect(
        problemsWith('tasks/01-word-count/starter/pubspec.yaml', 'name: x\n'),
        [problem('tasks/01-word-count/starter', '`starter: false`')],
      );
    });
  });

  group('a provenance record', () {
    test('needs agent, agent version, provider, model, date and task', () {
      for (final field in [
        'task',
        'agent',
        'agent_version',
        'provider',
        'model',
        'date',
      ]) {
        final text = edited(provenance, '$field: ', 'x_$field: ');
        expect(
          problemsWith(provenance, text),
          contains(problem(provenance, '`$field` is missing')),
          reason: field,
        );
      }
    });

    test('names the corpus task its directory is under', () {
      final text = edited(provenance, '01-word-count', '02-fix-the-clock');

      expect(problemsWith(provenance, text), [problem(provenance, '`task`')]);
    });

    test('agrees with the name of the sample directory', () {
      final text = edited(provenance, 'agent: some-agent', 'agent: another');

      expect(problemsWith(provenance, text), [
        problem(sampleDirectory, 'another-some-model-1.5-2026-01-05-'),
      ]);
    });

    test('has a real date', () {
      final text = edited(provenance, '2026-01-05', '2026-13-05');

      expect(
        problemsWith(provenance, text),
        contains(problem(provenance, '`date`')),
      );
    });

    test('takes the agent version as text', () {
      final text = edited(provenance, '"2.4.1"', '2.4');

      expect(problemsWith(provenance, text), [
        problem(provenance, '`agent_version`'),
      ]);
    });
  });

  group('a label', () {
    test('names a file of the sample package', () {
      final text = edited(labels, 'lib/word_count.dart', 'lib/words.dart');

      expect(problemsWith(labels, text), [problem(labels, 'lib/words.dart')]);
    });

    test('stays inside the sample package', () {
      final text = edited(labels, 'lib/word_count.dart', '../labels.yaml');

      expect(problemsWith(labels, text), [problem(labels, '`file`')]);
    });

    test('has a line range the file has', () {
      expect(
        problemsWith(labels, edited(labels, 'end_line: 3', 'end_line: 40')),
        [problem(labels, '`end_line`')],
      );
      expect(
        problemsWith(labels, edited(labels, 'end_line: 3', 'end_line: 1')),
        [problem(labels, '`end_line`')],
      );
      expect(
        problemsWith(labels, edited(labels, 'start_line: 2', 'start_line: 0')),
        [problem(labels, '`start_line`')],
      );
    });

    test('has a defect class of the list', () {
      final text = edited(labels, 'swallowed_error', 'sloppy');

      expect(problemsWith(labels, text), [problem(labels, 'sloppy')]);
    });

    test('needs a note, who labelled it and when', () {
      for (final field in ['note', 'labelled_by', 'labelled_on']) {
        final text = edited(labels, '    $field: ', '    x_$field: ');
        expect(
          problemsWith(labels, text),
          contains(problem(labels, '`$field` is missing')),
          reason: field,
        );
      }
    });

    test('is not written twice', () {
      final text = validCorpusFiles()[labels] ?? '';
      final entry = text.substring(text.indexOf('  - file'));

      expect(problemsWith(labels, '$text$entry'), [problem(labels, 'twice')]);
    });
  });

  test('a sample whose labelling is not finished is a problem', () {
    final text = edited(labels, 'complete: true', 'complete: false');

    expect(problemsWith(labels, text), [problem(labels, 'not finished')]);
  });

  group('an adjudication', () {
    test('says real defect or false positive', () {
      final text = edited(adjudications, 'false_positive', 'unsure');

      expect(problemsWith(adjudications, text), [
        problem(adjudications, '`verdict`'),
      ]);
    });

    test('is stored by a fingerprint in its published form', () {
      final text = edited(adjudications, someFingerprint, 'abc123');

      expect(problemsWith(adjudications, text), [
        problem(adjudications, '`fingerprint`'),
      ]);
    });

    test('is the only one of its fingerprint', () {
      final text = validCorpusFiles()[adjudications] ?? '';
      final entry = text.substring(text.indexOf('  - fingerprint'));

      expect(problemsWith(adjudications, '$text$entry'), [
        problem(adjudications, 'twice'),
      ]);
    });

    test('needs a rule, a note, who decided and when', () {
      for (final field in [
        'rule',
        'note',
        'adjudicated_by',
        'adjudicated_on',
      ]) {
        final text = edited(adjudications, '    $field: ', '    x_$field: ');
        expect(
          problemsWith(adjudications, text),
          contains(problem(adjudications, '`$field` is missing')),
          reason: field,
        );
      }
    });
  });

  group('the list of defect classes', () {
    const file = 'defect_classes.yaml';

    test('has every rule name the classes it is meant to catch', () {
      final text = edited(file, '  avoid_dynamic: [untyped_value]\n', '');

      expect(problemsWith(file, text), [problem(file, 'avoid_dynamic')]);
    });

    test('lets a rule name only classes of the list', () {
      final text = edited(file, '[untyped_value]', '[untyped_value, vague]');

      expect(problemsWith(file, text), [problem(file, 'vague')]);
    });

    test('lets a rule not name an empty list', () {
      final text = edited(file, '[untyped_value]', '[]');

      expect(problemsWith(file, text), [problem(file, 'avoid_dynamic')]);
    });

    test('names no rule that does not exist', () {
      final text = edited(
        file,
        'sdk_lints:',
        '  avoid_everything: [other]\nsdk_lints:',
      );

      expect(problemsWith(file, text), [problem(file, 'avoid_everything')]);
    });

    test('has every blocking SDK lint name the classes it is meant to '
        'catch, under a section of its own', () {
      final text = edited(
        file,
        'sdk_lints:\n  empty_catches: [swallowed_error]\n',
        '  empty_catches: [swallowed_error]\nsdk_lints: {}\n',
      );

      expect(problemsWith(file, text), [
        problem(file, '`empty_catches` is not a rule of assay'),
        problem(file, 'The SDK lint `empty_catches` names no defect class'),
      ]);
    });

    test('names under the SDK lints only those the measurement judges, and '
        'no rule of assay', () {
      final text =
          '${validCorpusFiles()[file]}'
          '  avoid_print: [other]\n'
          '  avoid_dynamic: [untyped_value]\n';

      expect(problemsWith(file, text), [
        problem(file, '`avoid_print` is not a blocking SDK lint'),
        problem(file, '`avoid_dynamic` is not a blocking SDK lint'),
      ]);
    });
  });

  test('a file that is not YAML is a problem and stops nothing else', () {
    final reading = readMemoryCorpus({
      provenance: 'task: [unclosed\n',
      'tasks/01-word-count/assignment.md': null,
    });

    expect(reading.problems, [
      problem('tasks/01-word-count/assignment.md', 'is missing'),
      problem(provenance, 'not YAML'),
    ]);
  });
}
