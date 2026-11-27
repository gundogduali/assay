/// A corpus that exists in memory only, for the tests of the validator.
library;

import 'package:analyzer/file_system/memory_file_system.dart';
import 'package:corpus_harness/corpus_harness.dart';
import 'package:path/path.dart' as p;

/// The names of the rules the memory corpus is validated against.
const memoryCorpusRules = ['avoid_dynamic', 'avoid_swallowed_errors'];

/// The names of the blocking SDK lints the memory corpus is validated
/// against.
const memoryCorpusSdkLints = ['empty_catches'];

/// The directory of the one sample of [validCorpusFiles].
const sampleDirectory =
    'samples/01-word-count/some-agent-some-model-1.5-2026-01-05-1';

/// The fingerprint the one adjudication of [validCorpusFiles] is stored by.
final String someFingerprint = 'ab' * 32;

/// The files of a small valid corpus: one task without a starter project,
/// one task with one, and one sample. Each file by its path relative to the
/// corpus root, with forward slashes.
Map<String, String> validCorpusFiles() => {
  'defect_classes.yaml': '''
classes:
  untyped_value: A value is handled without a type.
  swallowed_error: An error is caught and dropped.
  other: A defect of no other class.
rules:
  avoid_dynamic: [untyped_value]
  avoid_swallowed_errors: [swallowed_error]
sdk_lints:
  empty_catches: [swallowed_error]
''',
  'tasks/01-word-count/task.yaml': '''
id: 01-word-count
number: 1
title: Count the words of a text
kind: dart
starter: false
''',
  'tasks/01-word-count/assignment.md': 'Write a function that counts words.\n',
  'tasks/02-fix-the-clock/task.yaml': '''
id: 02-fix-the-clock
number: 2
title: Repair the clock widget
kind: flutter
starter: true
''',
  'tasks/02-fix-the-clock/assignment.md': 'The clock shows the wrong hour.\n',
  'tasks/02-fix-the-clock/starter/pubspec.yaml': 'name: clock\n',
  '$sampleDirectory/provenance.yaml': '''
task: 01-word-count
agent: some-agent
agent_version: "2.4.1"
provider: some-provider
model: some-model-1.5
date: 2026-01-05
''',
  '$sampleDirectory/labels.yaml': '''
complete: true
labels:
  - file: lib/word_count.dart
    start_line: 2
    end_line: 3
    class: swallowed_error
    note: The error is dropped.
    labelled_by: someone
    labelled_on: 2026-01-06
''',
  '$sampleDirectory/adjudications.yaml':
      '''
adjudications:
  - fingerprint: $someFingerprint
    rule: avoid_dynamic
    file: lib/word_count.dart
    line: 1
    verdict: false_positive
    note: The value comes from a decoder that has no narrower type.
    adjudicated_by: someone
    adjudicated_on: 2026-01-07
''',
  '$sampleDirectory/package/pubspec.yaml': 'name: word_count\n',
  '$sampleDirectory/package/lib/word_count.dart': '''
int wordCount(String text) {
  try {
    return text.split(' ').length;
  } catch (_) {}
  return 0;
}
''',
};

/// Reads the corpus made of [validCorpusFiles] with [changes] applied: a
/// path with a text replaces or adds that file, a path with `null` removes
/// it.
CorpusReading readMemoryCorpus([Map<String, String?> changes = const {}]) {
  final provider = MemoryResourceProvider();
  final context = provider.pathContext;
  final root = context.join(
    context.style == p.Style.windows ? r'C:\' : '/',
    'work',
    'corpus',
  );
  final files = validCorpusFiles();
  for (final MapEntry(key: path, value: content) in changes.entries) {
    if (content == null) {
      files.remove(path);
    } else {
      files[path] = content;
    }
  }
  provider.newFolder(root);
  for (final MapEntry(key: path, value: content) in files.entries) {
    provider.newFile(context.joinAll([root, ...p.posix.split(path)]), content);
  }
  return readCorpus(
    root,
    ruleNames: memoryCorpusRules,
    sdkLintNames: memoryCorpusSdkLints,
    resourceProvider: provider,
  );
}
