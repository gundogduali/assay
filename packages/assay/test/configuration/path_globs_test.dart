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

    test('read a pattern that ends in a slash as the directory it names, '
        'as the analyzer does: the slash changes nothing', () {
      final sub = globs(['lib/sub/']);
      final lib = globs(['lib/']);
      final anywhere = globs(['**/sub/']);

      expect(sub.matches('/project/lib/sub/b.dart'), isTrue);
      expect(sub.matches('/project/lib/sub/deep/c.dart'), isTrue);
      expect(sub.matches('/project/lib/a.dart'), isFalse);
      expect(sub.matches('/project/other/sub/d.dart'), isFalse);
      expect(lib.matches('/project/lib/a.dart'), isTrue);
      expect(lib.matches('/project/lib/sub/b.dart'), isTrue);
      expect(lib.matches('/project/test/a_test.dart'), isFalse);
      expect(anywhere.matches('/project/lib/sub/b.dart'), isTrue);
      expect(anywhere.matches('/project/other/sub/d.dart'), isTrue);
      expect(anywhere.matches('/project/lib/a.dart'), isFalse);
    });

    test('read a pattern by its parts between slashes, as the analyzer '
        'does: two slashes in a row are one, a file named with a slash at '
        'its end is that file, and a leading `./` matches nothing', () {
      expect(globs(['lib//sub']).matches('/project/lib/sub/b.dart'), isTrue);
      expect(
        globs(['lib/sub/b.dart/']).matches('/project/lib/sub/b.dart'),
        isTrue,
      );
      expect(globs(['lib/*/']).matches('/project/lib/sub/b.dart'), isTrue);
      expect(globs(['./lib/sub/']).matches('/project/lib/sub/b.dart'), isFalse);
      expect(globs(['', '/']).matches('/project/lib/sub/b.dart'), isFalse);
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
