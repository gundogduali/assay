import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/outcome.dart';
import '../../../../tool/release/provenance.dart';
import '../../../../tool/release/release_checks.dart';

/// Stand-in names: the check is shown with words of its own, and the names
/// it looks for in the real repository are never written anywhere in it.
const _standIns = 'Frobnicate Widgets, qzx';

void main() {
  group('the names the provenance check looks for', () {
    test('are each line and each part between commas of the variable, '
        'without spaces, the empty ones left out', () {
      expect(provenanceTermsOf(' first one ,\nsecond\n\n,'), [
        'first one',
        'second',
      ]);
      expect(provenanceTermsOf(null), isEmpty);
    });

    test('are found in any case, with their words together or apart by '
        'any separator, and not as a part of a longer word', () {
      final pattern = patternOfTerm('Frobnicate Widgets');

      for (final text in [
        'frobnicate_widgets',
        'FROBNICATE-WIDGETS',
        'FrobnicateWidgets',
        'see frobnicate.widgets.',
        'package:frobnicate_widgets/x.dart',
      ]) {
        expect(pattern.hasMatch(text), isTrue, reason: text);
      }
      for (final text in ['frobnicate', 'xfrobnicate_widgets', 'widgets']) {
        expect(pattern.hasMatch(text), isFalse, reason: text);
      }
      expect(patternOfTerm('qzx').hasMatch('a qzx_lints b'), isTrue);
      expect(patternOfTerm('qzx').hasMatch('aqzxb'), isFalse);
    });

    test('are found in camelCase, before and after a digit and before a '
        'word in capitals, and not within a word written in one case', () {
      final pattern = patternOfTerm('Frobnicate Widgets');
      final short = patternOfTerm('qzx');

      for (final text in [
        'class FrobnicateWidgetsRule {}',
        'final frobnicateWidgetsConfig = 1;',
        'myFrobnicateWidgets',
        'frobnicate_widgets2',
        'FROBNICATEWIDGETSConfig',
      ]) {
        expect(pattern.hasMatch(text), isTrue, reason: text);
      }
      for (final text in ['qzxConfig', 'QzxRule', 'qzx2', '2qzx', 'aQzx']) {
        expect(short.hasMatch(text), isTrue, reason: text);
      }
      for (final text in ['qzxa', 'QZXA', 'Aqzx', 'aqzx', 'QZXa']) {
        expect(short.hasMatch(text), isFalse, reason: text);
      }
    });
  });

  group('the provenance check, in a repository', () {
    late Directory repository;

    setUp(() {
      repository = Directory.systemTemp.createTempSync('assay_provenance_');
      final init = Process.runSync('git', [
        'init',
        '--quiet',
      ], workingDirectory: repository.path);
      expect(init.exitCode, 0, reason: '${init.stderr}');
      _write(repository.path, {
        'README.md': '# A project\n',
        'lib/plain.dart': 'void main() {}\n',
      });
    });

    tearDown(() => repository.deleteSync(recursive: true));

    test('passes where no file and no path holds a supplied name', () {
      final outcome = provenance(Repository(repository.path), _standIns);

      expect(outcome.verdict, Verdict.passed);
      expect(outcome.text, contains('2 names looked for in 2 files'));
    });

    test('fails on a file that holds a supplied name, at its line, and on '
        'a path, and does not print the name, in the path neither', () {
      _write(repository.path, {
        'lib/ported.dart': '// A port\n// of frobnicate_widgets.\n',
        'notes/qzx.md': 'nothing\n',
        'lib/src/frobnicate_widgets_rules.dart': '\n',
        'assets/image.png': '\x89PNG\x00\x00 QZX \x00',
        '.gitignore': 'ignored/\n',
        'ignored/qzx.txt': 'qzx\n',
      });

      final outcome = provenance(Repository(repository.path), _standIns);

      expect(outcome.verdict, Verdict.failed);
      expect(outcome.lines, [
        'the bytes of assets/image.png hold name 2',
        'lib/ported.dart:2 holds name 1',
        'the path `lib/src/…_rules.dart` holds name 1',
        'the path `notes/….md` holds name 2',
      ]);
      expect(outcome.text.toLowerCase(), isNot(contains('frobnicate')));
    });

    test('fails clearly when no name is supplied, naming the variable and '
        'the way to skip it', () {
      for (final terms in [null, ' , \n']) {
        final outcome = provenance(Repository(repository.path), terms);

        expect(outcome.verdict, Verdict.failed);
        expect(outcome.lines.single, contains(provenanceVariable));
        expect(outcome.lines.single, contains('--skip-provenance'));
      }
    });
  });
}

/// Writes each file of [files], by its path below [root] with forward
/// slashes, with its content.
void _write(String root, Map<String, String> files) {
  for (final MapEntry(key: path, value: content) in files.entries) {
    File(p.joinAll([root, ...p.posix.split(path)]))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }
}
