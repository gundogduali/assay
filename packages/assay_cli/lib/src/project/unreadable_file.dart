import 'dart:convert';

import 'package:analyzer/file_system/file_system.dart';
import 'package:assay_cli/src/result/result_file.dart';

/// Why [onDisk], a file of a project as it is on disk, cannot be judged, or
/// `null` when it can: it cannot be read, or what it holds is not valid
/// UTF-8. What is returned says why, in the place of a compile error of
/// the file a result names [file].
CompileError? whyNotReadable(File onDisk, {required String file}) {
  final List<int> bytes;
  try {
    bytes = onDisk.readAsBytesSync();
  } on FileSystemException catch (exception) {
    return CompileError.notJudged(
      file: file,
      code: CompileError.fileCannotBeRead,
      message:
          'assay could not judge this file: it cannot be read '
          '(${exception.message}).',
    );
  }
  try {
    utf8.decode(bytes);
    return null;
  } on FormatException catch (exception) {
    final before = bytes.take(exception.offset ?? 0);
    final line = before.where((byte) => byte == _lineFeed).length + 1;
    return CompileError.notJudged(
      file: file,
      code: CompileError.fileIsNotUtf8,
      message:
          'assay could not judge this file: it is not valid UTF-8, at line '
          '$line. The Dart compiler does not compile such a file, and the '
          'analyzer reads it as if it were not there. Save the file as '
          'UTF-8.',
    );
  }
}

const _lineFeed = 0x0A;
