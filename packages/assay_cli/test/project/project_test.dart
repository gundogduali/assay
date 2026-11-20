import 'package:analyzer/file_system/memory_file_system.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('the path a result names a file by', () {
    test('is relative to the project root', () {
      final project = Project(
        '/work/project',
        resourceProvider: MemoryResourceProvider(context: p.posix),
      );

      expect(
        project.relativePath('/work/project/lib/src/a.dart'),
        'lib/src/a.dart',
      );
    });

    test('has forward slashes where the platform writes backslashes', () {
      final project = Project(
        r'C:\work\project',
        resourceProvider: MemoryResourceProvider(context: p.windows),
      );

      expect(
        project.relativePath(r'C:\work\project\lib\src\a.dart'),
        'lib/src/a.dart',
      );
    });
  });
}
