@TestOn('!windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';

/// A program in a temporary directory that stands for assay: it runs
/// [body], a shell script, with the arguments it is given.
String _program(String body) {
  final program = joinPath([temporaryDirectory(), 'assay']);
  File(program).writeAsStringSync('#!/bin/sh\n$body\n');
  Process.runSync('chmod', ['+x', program]);
  return program;
}

/// Whether the process [pid] runs.
bool _runs(int pid) => Process.runSync('kill', ['-0', '$pid']).exitCode == 0;

/// Waits until the file at [path] exists.
Future<void> _until(String path) async {
  while (!File(path).existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('the marker that runs assay', () {
    test('runs `assay mark --out <file>` in the project root, after the '
        'arguments it is given, with `--cross-file` where asked', () async {
      final root = temporaryDirectory();
      final program = _program(r'out="$4"; echo "$PWD $*" > "$out"');
      final marker = AssayMarker([program, 'before']);
      final plain = pathIn(root, 'plain.mark');
      final crossFile = pathIn(root, 'cross.mark');

      await marker.mark(projectRoot: root, out: plain, crossFile: false);
      await marker.mark(projectRoot: root, out: crossFile, crossFile: true);

      expect(
        File(plain).readAsStringSync(),
        '$root before mark --out $plain\n',
      );
      expect(
        File(crossFile).readAsStringSync(),
        '$root before mark --out $crossFile --cross-file\n',
      );
    });

    test('fails with what assay said where it ends with another exit code '
        'than 0', () async {
      final root = temporaryDirectory();
      final marker = AssayMarker([
        _program('echo "git did not answer" >&2; exit 3'),
      ]);

      await expectLater(
        marker.mark(
          projectRoot: root,
          out: pathIn(root, 'm'),
          crossFile: false,
        ),
        throwsA(
          isA<MarkFailure>().having(
            (failure) => failure.message,
            'message',
            allOf(contains('exit code 3'), contains('git did not answer')),
          ),
        ),
      );
    });

    test('fails where the program cannot be started', () async {
      final root = temporaryDirectory();
      final marker = AssayMarker([
        joinPath([root, 'no-such-program']),
      ]);

      await expectLater(
        marker.mark(
          projectRoot: root,
          out: pathIn(root, 'm'),
          crossFile: false,
        ),
        throwsA(isA<MarkFailure>()),
      );
    });

    test('hands a request to end on to assay, and fails with it once assay '
        'has ended', () async {
      final root = temporaryDirectory();
      final ended = pathIn(root, 'ended.txt');
      final ready = pathIn(root, 'ready');
      final requests = StreamController<ProcessSignal>();
      addTearDown(requests.close);
      final marking = AssayMarker(
        [
          _program('''
trap 'echo ended > $ended; exit 143' TERM
touch $ready
while true; do sleep 0.05; done'''),
        ],
        ending: EndRequests(requests: requests.stream),
      ).mark(projectRoot: root, out: pathIn(root, 'm'), crossFile: true);
      await _until(ready);

      requests.add(ProcessSignal.sigterm);

      await expectLater(
        marking,
        throwsA(
          isA<MarkFailure>().having(
            (failure) => failure.endedBy,
            'endedBy',
            ProcessSignal.sigterm,
          ),
        ),
      );
      expect(File(ended).existsSync(), isTrue);
    });

    test('ends assay with every process it started where it does not end '
        'by itself', () async {
      final root = temporaryDirectory();
      final ready = pathIn(root, 'ready');
      final childFile = pathIn(root, 'child.txt');
      final requests = StreamController<ProcessSignal>();
      addTearDown(requests.close);
      final marking = AssayMarker(
        [
          _program('''
trap '' TERM INT
sleep 300 &
echo \$! > $childFile
touch $ready
wait'''),
        ],
        ending: EndRequests(
          requests: requests.stream,
          grace: const Duration(milliseconds: 300),
        ),
      ).mark(projectRoot: root, out: pathIn(root, 'm'), crossFile: false);
      await _until(ready);
      final child = int.parse(File(childFile).readAsStringSync().trim());

      requests.add(ProcessSignal.sigint);

      await expectLater(marking, throwsA(isA<MarkFailure>()));
      expect(_runs(child), isFalse);
    });
  });
}
