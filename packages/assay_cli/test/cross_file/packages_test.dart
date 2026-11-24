/// How the cross-file checks read the pubspec of a package: whether the
/// type of the package is known, and what it is.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

void main() {
  group('the pubspec of a package, as the cross-file checks read it,', () {
    test('gives the type of a package that it names', () {
      expect(ProjectPackages.readPubspec('name: app\npublish_to: none\n'), (
        notPublished: true,
        inWorkspace: false,
        name: 'app',
        whyNotKnown: null,
      ));
      expect(
        ProjectPackages.readPubspec('name: library\nresolution: workspace\n'),
        (
          notPublished: false,
          inWorkspace: true,
          name: 'library',
          whyNotKnown: null,
        ),
      );
    });

    test('leaves the type of the package not known, and says why, where it '
        'is not valid YAML, holds no map or names no package', () {
      for (final (pubspec, why) in [
        (
          'name: app\npublish_to: none\ndev_dependencies: [\n',
          'is not valid YAML',
        ),
        ('', 'holds no YAML map'),
        ('- name: app\n', 'holds no YAML map'),
        ('publish_to: none\n', 'names no package'),
        ('name: [app]\npublish_to: none\n', 'names no package'),
      ]) {
        expect(ProjectPackages.readPubspec(pubspec), (
          notPublished: false,
          inWorkspace: false,
          name: null,
          whyNotKnown: why,
        ), reason: pubspec);
      }
    });
  });

  group('a package whose type is not known', () {
    test('counts as one whose type is not known, and as publishable', () {
      const package = DartPackage(
        root: '/project',
        isPublishable: true,
        whyTypeIsNotKnown: 'is not valid YAML',
      );

      expect(package.isTypeKnown, isFalse);
      expect(package.hasPublicApi, isTrue);
      expect(
        const DartPackage(root: '/project', isPublishable: false).isTypeKnown,
        isTrue,
      );
    });
  });
}
