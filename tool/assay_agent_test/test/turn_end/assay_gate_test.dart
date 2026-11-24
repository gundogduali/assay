@TestOn('mac-os || linux')
@Tags(['processes'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';

/// A shell script that stands in for assay, with [body] as what it does.
String _script(String root, String body) {
  final path = pathIn(root, 'assay.sh');
  File(path).writeAsStringSync('#!/bin/sh\n$body\n');
  return path;
}

/// The request of a run of the gate in [root].
GateRequest _request(String root, {Map<String, Object?>? changes}) =>
    GateRequest(
      projectRoot: root,
      mark: '.dart_tool/assay_agent/marks/s-1.1.mark',
      reportPath: '.dart_tool/assay_agent/reports/gate-changed-s-1.txt',
      changes: changes,
    );

/// Whether the process [pid] runs.
bool _runs(int pid) => Process.runSync('kill', ['-0', '$pid']).exitCode == 0;

/// Waits until the file at [path] exists.
Future<void> _until(String path) async {
  while (!File(path).existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('the gate program that runs assay', () {
    test('runs `assay gate` on the change since the mark in the project, '
        'and reads the result it wrote', () async {
      final root = temporaryDirectory();
      final script = _script(root, r'''
printf '%s\n' "$@" > arguments.txt
pwd > directory.txt
for argument in "$@"; do
  case "$argument" in json:*) result="${argument#json:}" ;; esac
done
echo '{"verdict": "pass"}' > "$result"
echo 'a warning' >&2
exit 1''');

      final outcome = await AssayGate([
        '/bin/sh',
        script,
      ]).judge(_request(root, changes: const {'changed': <Object?>[]}));

      final finished = outcome as GateFinished;
      expect(finished.exitCode, 1);
      expect(finished.result, '{"verdict": "pass"}\n');
      expect(finished.errors, 'a warning\n');
      final arguments = File(pathIn(root, 'arguments.txt')).readAsLinesSync();
      expect(arguments.take(5), [
        'gate',
        '--scope',
        'changed',
        '--since',
        '.dart_tool/assay_agent/marks/s-1.1.mark',
      ]);
      expect(arguments[5], '--changes');
      expect(arguments[7], '--reporter');
      expect(arguments[8], startsWith('json:'));
      expect(arguments.sublist(9), [
        '--full-report',
        '.dart_tool/assay_agent/reports/gate-changed-s-1.txt',
      ]);
      expect(
        File(pathIn(root, 'directory.txt')).readAsStringSync().trim(),
        root,
      );
    });

    test('hands the list of changes over in a file', () async {
      final root = temporaryDirectory();
      final script = _script(root, r'''
while [ "$1" != "--changes" ]; do shift; done
cp "$2" list.json''');
      const changes = {
        'changed': [
          {
            'path': 'lib/a.dart',
            'before': {'absent': true},
          },
        ],
      };

      await AssayGate([
        '/bin/sh',
        script,
      ]).judge(_request(root, changes: changes));

      expect(
        jsonDecode(File(pathIn(root, 'list.json')).readAsStringSync()),
        changes,
      );
    });

    test('says so where the program cannot be started', () async {
      final root = temporaryDirectory();

      final outcome = await AssayGate([
        pathIn(root, 'no-such-assay'),
      ]).judge(_request(root));

      expect(outcome, isA<AssayNotStarted>());
    });

    test('hands a request to end on to assay, and waits for it', () async {
      final root = temporaryDirectory();
      final script = _script(root, '''
trap 'echo ended > ended.txt; exit 143' TERM
touch ready
while true; do sleep 0.05; done''');
      final requests = StreamController<ProcessSignal>();
      addTearDown(requests.close);

      final judged = AssayGate([
        '/bin/sh',
        script,
      ], ending: EndRequests(requests: requests.stream)).judge(_request(root));
      await _until(pathIn(root, 'ready'));
      requests.add(ProcessSignal.sigterm);

      final outcome = await judged;
      expect(outcome, isA<GateEnded>());
      expect((outcome as GateEnded).signal, ProcessSignal.sigterm);
      expect(File(pathIn(root, 'ended.txt')).existsSync(), isTrue);
    });

    test('ends assay with every process it started where it does not end '
        'by itself', () async {
      final root = temporaryDirectory();
      final script = _script(root, r'''
trap '' TERM INT
sleep 300 &
echo $! > child.txt
touch ready
wait''');
      final requests = StreamController<ProcessSignal>();
      addTearDown(requests.close);

      final judged = AssayGate(
        ['/bin/sh', script],
        ending: EndRequests(
          requests: requests.stream,
          grace: const Duration(milliseconds: 300),
        ),
      ).judge(_request(root));
      await _until(pathIn(root, 'ready'));
      final child = int.parse(
        File(pathIn(root, 'child.txt')).readAsStringSync().trim(),
      );
      requests.add(ProcessSignal.sigint);

      expect(await judged, isA<GateEnded>());
      expect(_runs(child), isFalse);
    });
  });
}
