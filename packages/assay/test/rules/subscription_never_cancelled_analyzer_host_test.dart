import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `subscription_never_cancelled`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = SubscriptionNeverCancelled();

  const source = '''
abstract class Notifier {
  void dispose() {}
}

class Counter extends Notifier {
  Counter(Stream<int> changes) {
    changes.listen(print);
  }
}
''';

  group('subscription_never_cancelled in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'changes.listen(print)'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'dart:async';

abstract class Notifier {
  void dispose() {}
}

class Counter extends Notifier {
  Counter(Stream<int> changes) {
    _subscription = changes.listen(print);
    Stream.value(1).listen(print);
  }

  late final StreamSubscription<int> _subscription;

  @override
  void dispose() => _subscription.cancel();
}
''', []),
      );
    });
  });
}
