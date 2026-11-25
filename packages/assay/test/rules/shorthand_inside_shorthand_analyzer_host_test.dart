import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `shorthand_inside_shorthand`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ShorthandInsideShorthand();

  const source = '''
class Radius {
  const Radius.circular(this.size);
  final double size;
  static const zero = Radius.circular(0);
}

class Corners {
  const Corners.all(this.radius);
  final Radius radius;
}

Corners round() => .all(.circular(8));
''';

  group('shorthand_inside_shorthand in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '.circular(8)'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Radius {
  const Radius.circular(this.size);
  final double size;
  static const zero = Radius.circular(0);
}

class Corners {
  const Corners.all(this.radius);
  final Radius radius;
}

Corners plain() => .all(.zero);
Corners inner() => Corners.all(.circular(8));
''', []),
      );
    });
  });
}
