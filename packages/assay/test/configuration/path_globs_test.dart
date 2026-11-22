import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('path globs, relative to their directory,', () {
    PathGlobs globs(List<String> patterns) =>
        PathGlobs(patterns, root: '/project', pathContext: p.posix);

    test('match a file below a directory named with two stars', () {
      final legacy = globs(['lib/legacy/**']);

      expect(legacy.matches('/project/lib/legacy/old.dart'), isTrue);
      expect(legacy.matches('/project/lib/legacy/deep/older.dart'), isTrue);
      expect(legacy.matches('/project/lib/current.dart'), isFalse);
      expect(legacy.matches('/project/lib/legacy_notes.dart'), isFalse);
    });

    test('match a file name pattern in any directory, the root included', () {
      final generated = globs(['**/*.g.dart']);

      expect(generated.matches('/project/model.g.dart'), isTrue);
      expect(generated.matches('/project/lib/model.g.dart'), isTrue);
      expect(generated.matches('/project/lib/src/data/model.g.dart'), isTrue);
      expect(generated.matches('/project/lib/model.dart'), isFalse);
    });

    test('keep one star inside one directory', () {
      final direct = globs(['lib/*.dart']);

      expect(direct.matches('/project/lib/a.dart'), isTrue);
      expect(direct.matches('/project/lib/src/a.dart'), isFalse);
    });

    test('cover everything below a directory that a pattern names', () {
      final legacy = globs(['lib/legacy']);

      expect(legacy.matches('/project/lib/legacy/old.dart'), isTrue);
      expect(legacy.matches('/project/lib/legacy/deep/older.dart'), isTrue);
      expect(legacy.matches('/project/lib/legacy.dart'), isFalse);
    });

    test('match when any one pattern matches', () {
      final several = globs(['test/**', '**/*.mocks.dart']);

      expect(several.matches('/project/test/a_test.dart'), isTrue);
      expect(several.matches('/project/lib/a.mocks.dart'), isTrue);
      expect(several.matches('/project/lib/a.dart'), isFalse);
    });

    test('never match a file outside their directory', () {
      final all = globs(['**']);

      expect(all.matches('/project/lib/a.dart'), isTrue);
      expect(all.matches('/elsewhere/lib/a.dart'), isFalse);
    });

    test('match nothing when there is no pattern, or none that is a '
        'glob', () {
      expect(globs([]).matches('/project/lib/a.dart'), isFalse);
      expect(globs(['lib/[']).matches('/project/lib/['), isFalse);
    });

    test('read a path of another path style by its directories', () {
      final legacy = PathGlobs(
        const ['lib/legacy/**'],
        root: r'C:\project',
        pathContext: p.windows,
      );

      expect(legacy.matches(r'C:\project\lib\legacy\old.dart'), isTrue);
      expect(legacy.matches(r'C:\project\lib\current.dart'), isFalse);
    });
  });
}
