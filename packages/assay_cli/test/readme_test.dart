import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'support/fixtures.dart';

/// The packages whose readmes are checked: the three that are published.
const _packages = ['assay', 'assay_cli', 'assay_lints'];

/// A call of the program that a readme shows, as the words after `assay`.
final _call = RegExp(r'^assay((?: [^\s#]+)+)$');

void main() {
  for (final package in _packages) {
    group('the readme of $package', () {
      final readme = File(
        p.join(workspaceRoot(), 'packages', package, 'README.md'),
      ).readAsStringSync();
      final shown = _codeOf(readme);

      test('shows only calls of the program whose commands and options it '
          'has: each is in the help of its command', () async {
        for (final call in [
          for (final line in shown) ?_call.firstMatch(line)?.group(1),
        ]) {
          final (:command, :rest) = _split(call.trim().split(' '));
          final help = await _helpOf(command);

          expect(help, isNotNull, reason: 'assay ${command.join(' ')}');
          for (final word in rest) {
            expect(help, contains(word.split('=').first), reason: call);
          }
        }
      });

      test('keeps the snapshots in one place: the one that its gate '
          'compares with and its trend reads', () {
        final places = {
          for (final line in shown)
            if (_call.firstMatch(line)?.group(1) case final call?)
              ..._snapshotPlacesOf(call.trim().split(' ')),
        };
        expect(places.length, lessThanOrEqualTo(1), reason: '$places');
      });

      test('saves a cache of the snapshots from one run of a branch at a '
          'time: each fragment that saves one sets a concurrency group', () {
        for (final block in _fencedBlocks(readme)) {
          if (!block.contains('actions/cache/save')) continue;
          expect(block, contains('concurrency:'), reason: block);
          expect(block, contains('group:'), reason: block);
        }
      });

      test('gives every exit code of trend: 0, 2, and 3 where a report file '
          'cannot be written', () {
        final said = RegExp(
          r'`trend` exits with ([^.]*)\.',
        ).allMatches(readme.replaceAll('\n', ' '));
        for (final sentence in said) {
          for (final code in ['0 ', '2 ', '3 when a report file cannot be']) {
            expect(sentence.group(1), contains(code), reason: sentence[0]);
          }
        }
      });

      test('adopts only presets that assay_lints holds', () {
        final addresses = RegExp(r'package:assay_lints/(\w+)\.yaml');
        for (final line in shown) {
          for (final address in addresses.allMatches(line)) {
            final file = File(
              p.join(presetPackageRoot(), 'lib', '${address.group(1)}.yaml'),
            );
            expect(file.existsSync(), isTrue, reason: line);
          }
        }
      });

      test('activates only the package that installs the command '
          '`assay`', () {
        final pubspec = loadYaml(
          File(
            p.join(workspaceRoot(), 'packages', 'assay_cli', 'pubspec.yaml'),
          ).readAsStringSync(),
        );
        expect((pubspec as YamlMap)['executables'], contains('assay'));
        for (final line in shown) {
          if (RegExp(r'global (?:activate|run) (\S+)').firstMatch(line)
              case final activation?) {
            expect(activation.group(1), startsWith('assay_cli'), reason: line);
          }
        }
      });
    });
  }
}

/// The code a readme shows: every line of its fenced blocks, and every
/// span of inline code, each without the comment at its end.
List<String> _codeOf(String readme) => [
  for (final block in RegExp(
    r'^```[^\n]*\n(.*?)^```',
    multiLine: true,
    dotAll: true,
  ).allMatches(readme))
    for (final line in (block.group(1) ?? '').split('\n'))
      line.split(' # ').first.trim(),
  for (final span in RegExp('`([^`\n]+)`').allMatches(readme))
    span.group(1)?.trim() ?? '',
];

/// The text of every fenced block of [readme].
List<String> _fencedBlocks(String readme) => [
  for (final block in RegExp(
    r'^```[^\n]*\n(.*?)^```',
    multiLine: true,
    dotAll: true,
  ).allMatches(readme))
    block.group(1) ?? '',
];

/// [words] of a call split into the command, the words before the first
/// option and with it every option and the value after one.
({List<String> command, List<String> rest}) _split(List<String> words) {
  final first = words.indexWhere((word) => word.startsWith('-'));
  return first < 0
      ? (command: words, rest: const [])
      : (command: words.sublist(0, first), rest: words.sublist(first));
}

/// The places of snapshots that [words], a call of the program, names: what
/// `--snapshot` writes to and `--compare-with` compares with, and what
/// `trend` reads.
Iterable<String> _snapshotPlacesOf(List<String> words) sync* {
  for (final (index, word) in words.indexed) {
    for (final option in const ['--snapshot', '--compare-with']) {
      if (word.startsWith('$option=')) yield word.substring(option.length + 1);
      if (word == option && index + 1 < words.length) yield words[index + 1];
    }
  }
  if (words.firstOrNull == 'trend') {
    yield* words.skip(1).takeWhile((word) => !word.startsWith('-'));
  }
}

/// The help of the program's command [command], or null where the program
/// has no such command; run inside the test's own process.
Future<String?> _helpOf(List<String> command) async {
  final out = StringBuffer();
  final exitCode = await runAssay([
    ...command,
    '--help',
  ], CommandEnvironment(workingDirectory: '.', out: out, err: StringBuffer()));
  return exitCode == 0 ? '$out' : null;
}
