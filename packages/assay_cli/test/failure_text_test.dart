/// The words every part of the command-line host says a failure of a
/// program or of the file system in.
library;

import 'dart:io';

import 'package:assay_cli/src/failure_text.dart';
import 'package:test/test.dart';

void main() {
  group('the first line of what a program wrote', () {
    test('is its first line that is not blank, without the space around '
        'it', () {
      expect(
        firstLineOf('\n\n  fatal: not a repository \r\nmore\n'),
        'fatal: not a repository',
      );
      expect(firstLineOf('one line'), 'one line');
    });

    test('is empty where the program wrote nothing', () {
      expect(firstLineOf(''), isEmpty);
      expect(firstLineOf(' \n\t\n'), isEmpty);
    });
  });

  group('what is said of a file that could not be written', () {
    test('is what was tried, and what the operating system said of it', () {
      expect(
        fileErrorText(
          const FileSystemException(
            'Cannot open file',
            '/project/report.txt',
            OSError('Permission denied', 13),
          ),
        ),
        'Cannot open file (Permission denied)',
      );
    });

    test('is what was tried alone where the operating system said '
        'nothing', () {
      expect(
        fileErrorText(const FileSystemException('Cannot open file')),
        'Cannot open file',
      );
    });
  });
}
