import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/memory_project.dart';
import '../support/temporary_project.dart';
import '../support/test_rules.dart';

void main() {
  /// The root of a project on disk made of [files], in which the preset
  /// the project adopts switches the rules of [rules] on.
  Future<String> projectOf(Map<String, String> files, RuleRegistry rules) =>
      temporaryProject({
        '.dart_tool/package_config.json': jsonEncode({
          'configVersion': 2,
          'packages': [
            for (final (name, rootUri) in [
              ('assay_lints', '../assay_lints/'),
              ('temporary_project', '../'),
            ])
              {
                'name': name,
                'rootUri': rootUri,
                'packageUri': 'lib/',
                'languageVersion': '3.11',
              },
          ],
        }),
        presetPath: presetOf([for (final rule in rules.rules) rule.name]),
        'analysis_options.yaml': adoptsPreset,
        ...files,
      });

  /// Plans the fixes of [rules] in the project at [root], lets [between]
  /// act on the project's files, then writes the fixes and returns what
  /// became of each file.
  Future<List<WrittenFile>> fixed(
    String root,
    RuleRegistry rules, {
    void Function()? between,
  }) async {
    final project = Project(root);
    try {
      final configuration = project.readConfiguration(rules);
      final plan = await Fixer(rules: rules).plan(project, configuration);
      between?.call();
      return await writeFixes(plan, project, configuration, rules);
    } finally {
      await project.dispose();
    }
  }

  final rules = RuleRegistry(const [DeclareIntsAsNum()]);

  test('a file that could not be written, and a file left not compiling '
      'that could not be put back, make the run fail; every other outcome '
      'does not', () {
    expect([
      for (final outcome in FileOutcome.values)
        if (outcome.failsTheRun) outcome,
    ], unorderedEquals([FileOutcome.brokenByFix, FileOutcome.notWritten]));
  });

  group('writing the fixes of a project', () {
    test('writes each file with its fixes, and keeps its mode, its byte '
        'order mark and its line breaks', () async {
      final root = await projectOf({}, rules);
      final file = File(p.join(root, 'lib', 'a.dart'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([
          0xEF,
          0xBB,
          0xBF,
          ...utf8.encode('var first = 1;\r\nvar second = 2;\r\n'),
        ]);
      if (!Platform.isWindows) Process.runSync('chmod', ['640', file.path]);

      final written = await fixed(root, rules);

      expect(written.single.outcome, FileOutcome.written);
      expect(file.readAsBytesSync(), [
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('num first = 1;\r\nnum second = 2;\r\n'),
      ]);
      if (!Platform.isWindows) {
        expect(file.statSync().mode & 0x1FF, 0x1A0);
      }
      expect(
        Directory(p.join(root, '.dart_tool', 'assay')).listSync(),
        isEmpty,
      );
    });

    test('leaves a file alone that changed on disk after it was '
        'judged', () async {
      final root = await projectOf({'lib/a.dart': 'var count = 1;\n'}, rules);
      final file = File(p.join(root, 'lib', 'a.dart'));

      final written = await fixed(
        root,
        rules,
        between: () =>
            file.writeAsStringSync('var count = 1;\nvar more = 2;\n'),
      );

      expect(written.single.outcome, FileOutcome.changedMeanwhile);
      expect(file.readAsStringSync(), 'var count = 1;\nvar more = 2;\n');
    });

    test('puts a file back that does not compile after its fixes, and says '
        'what the fixes broke', () async {
      final breaking = RuleRegistry(const [
        DeclareIntsAsNum(write: declareAsMisspeltType),
      ]);
      final root = await projectOf({
        'lib/a.dart': 'var count = 1;\n',
        'lib/b.dart': 'var other = 2;\n',
      }, breaking);

      final written = await fixed(root, breaking);

      expect(written.map((file) => file.outcome), [
        FileOutcome.putBack,
        FileOutcome.putBack,
      ]);
      expect(written.first.reason, startsWith('1:1: '));
      expect(written.first.reason, contains('nmu'));
      expect(
        File(p.join(root, 'lib', 'a.dart')).readAsStringSync(),
        'var count = 1;\n',
      );
      expect(
        File(p.join(root, 'lib', 'b.dart')).readAsStringSync(),
        'var other = 2;\n',
      );
    });

    test('says where the fixes broke a file it puts back at the line and '
        'column of the file as it is on disk again, also where another fix '
        'took lines away above it', () async {
      final breaking = RuleRegistry(const [
        NoCommentedOutCode(),
        DeclareIntsAsNum(write: declareAsMisspeltType),
      ]);
      const source = '''
// void start() {
//   run();
// }
var count = 1;
''';
      final root = await projectOf({'lib/a.dart': source}, breaking);

      final written = await fixed(root, breaking);

      expect(written.single.outcome, FileOutcome.putBack);
      expect(written.single.reason, startsWith('4:1: '));
      expect(File(p.join(root, 'lib', 'a.dart')).readAsStringSync(), source);
    });

    test('says why a file could not be written, and writes the other '
        'files', () async {
      final root = await projectOf({
        'lib/a.dart': 'var count = 1;\n',
        'lib/b.dart': 'var other = 2;\n',
      }, rules);
      final locked = File(p.join(root, 'lib', 'a.dart'));
      Process.runSync('chmod', ['444', locked.path]);
      addTearDown(() => Process.runSync('chmod', ['644', locked.path]));

      final written = await fixed(root, rules);

      expect(written.map((file) => file.outcome), [
        FileOutcome.notWritten,
        FileOutcome.written,
      ]);
      expect(written.first.reason, isNotEmpty);
      expect(locked.readAsStringSync(), 'var count = 1;\n');
      expect(
        File(p.join(root, 'lib', 'b.dart')).readAsStringSync(),
        'num other = 2;\n',
      );
    }, testOn: '!windows');
  });
}
