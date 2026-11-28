import 'dart:io';

import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('the options files of a project on disk', () {
    late Directory project;

    setUp(() {
      project = Directory.systemTemp.createTempSync('assay_options_files_');
    });

    tearDown(() {
      project.deleteSync(recursive: true);
    });

    String rootOptions() => p.join(project.path, OptionsFiles.fileName);

    /// The configuration errors of the project, each as
    /// `<kind>: <message>`.
    List<String> errors() => [
      for (final error in OptionsFiles(
        rootOptionsFile: rootOptions(),
        resourceProvider: PhysicalResourceProvider.INSTANCE,
        packageFileOf: (_) => null,
      ).readConfiguration(ruleRegistry).errors)
        '${error.kind.name}: ${error.message}',
    ];

    test('read a project with no root options file as one with an empty '
        'file: it adopts no preset', () {
      expect(errors(), [startsWith('noPreset: No preset is adopted')]);
    });

    test('say that the root options file cannot be read where it is not '
        'text in UTF-8, and not that no preset is adopted', () {
      File(
        rootOptions(),
      ).writeAsBytesSync(const [0xff, 0xfe, 0x00, 0x80, 0xc3, 0x28]);

      expect(errors(), [
        allOf(startsWith('invalidOptionsFile: '), contains('cannot be read')),
      ]);
    });

    test('say the same where a directory has the name of the root options '
        'file', () {
      Directory(rootOptions()).createSync();

      expect(errors(), [
        allOf(startsWith('invalidOptionsFile: '), contains('cannot be read')),
      ]);
    });

    test('say of an included file that is not text in UTF-8 that it cannot '
        'be read, in the file that includes it', () {
      File(rootOptions()).writeAsStringSync('include: shared.yaml\n');
      File(
        p.join(project.path, 'shared.yaml'),
      ).writeAsBytesSync(const [0xff, 0xfe, 0x00, 0x80, 0xc3, 0x28]);

      expect(errors(), [
        allOf(startsWith('invalidInclude: '), contains('cannot be read')),
      ]);
    });

    test('exclude a Dart file that declares itself generated code in its '
        'leading comment, of which only the start is read', () {
      File(rootOptions()).writeAsStringSync('');
      final generated = p.join(project.path, 'lib', 'model.mapper.dart');
      final written = p.join(project.path, 'lib', 'model.dart');
      final code = 'int value = 1;\n' * 100000;
      File(generated)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('// GENERATED CODE - DO NOT MODIFY BY HAND\n$code');
      File(written).writeAsStringSync('// The model.\n$code');
      final files = OptionsFiles(
        rootOptionsFile: rootOptions(),
        resourceProvider: PhysicalResourceProvider.INSTANCE,
        packageFileOf: (_) => null,
      );
      final exclusions = files.exclusionsOf(
        files.readConfiguration(ruleRegistry),
      );

      expect(exclusions.excludesFile(generated), isTrue);
      expect(exclusions.excludesFile(written), isFalse);
      expect(
        leadingTextOfFile(PhysicalResourceProvider.INSTANCE, generated),
        hasLength(lessThan(code.length ~/ 10)),
      );
      expect(
        leadingTextOfFile(
          PhysicalResourceProvider.INSTANCE,
          p.join(project.path, 'lib', 'missing.dart'),
        ),
        isNull,
      );
    });
  });
}
