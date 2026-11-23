/// The Dart programs that the tests of one file start, each compiled once.
///
/// `dart <program>.dart` compiles the program from its source at every
/// start: for the command-line program, and for a program of the test
/// support that uses its library, that takes seconds and keeps the cores of
/// the machine busy. Compiled once to a kernel file, the same source starts
/// in a fraction of a second with `dart <kernel file>`, and runs as it does
/// from source: the kernel file holds the program and every library it
/// imports, from the packages of this workspace.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fixtures.dart';

/// The programs the tests of one file start, each compiled when a test
/// first asks for it, and kept until the tests of the file are over.
final class CompiledPrograms {
  /// Creates the programs of the tests declared after it. It is created
  /// where the tests of a file are declared, in `main`: what it compiled is
  /// deleted when those tests are over.
  CompiledPrograms() {
    tearDownAll(_delete);
  }

  final _kernels = <String, Future<String>>{};

  Directory? _directory;

  /// The kernel file of the program at [program], a path relative to the
  /// root of the `assay_cli` package with forward slashes: compiled from
  /// the source as it is when a test first asks for it.
  Future<String> kernelOf(String program) =>
      _kernels[program] ??= _compile(program);

  Future<String> _compile(String program) async {
    final directory = _directory ??= Directory.systemTemp.createTempSync(
      'assay_compiled_',
    );
    final kernel = p.join(
      directory.path,
      '${p.posix.basenameWithoutExtension(program)}_${_kernels.length}.dill',
    );
    final compilation = await Process.run(Platform.resolvedExecutable, [
      'compile',
      'kernel',
      '--output',
      kernel,
      p.joinAll([packageRoot(), ...p.posix.split(program)]),
    ], workingDirectory: packageRoot());
    if (compilation.exitCode != 0) {
      fail(
        '`$program` did not compile (exit code ${compilation.exitCode}):\n'
        '${compilation.stdout}\n${compilation.stderr}',
      );
    }
    return kernel;
  }

  void _delete() {
    if (_directory case final directory? when directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  }
}
