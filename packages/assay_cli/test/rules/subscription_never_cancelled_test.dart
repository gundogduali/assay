import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = SubscriptionNeverCancelled();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places, {
    Placed placed = const Placed(),
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  const base = '''
import 'dart:async';

abstract class Notifier {
  void notify() {}

  void dispose() {}
}

class Repository {
  Stream<int> get changes => Stream.periodic(Duration.zero, (i) => i);
}
''';

  group('subscription_never_cancelled declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'subscription_never_cancelled');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('subscription_never_cancelled reports', () {
    test('a listen whose subscription is dropped in a class that inherits a '
        'dispose, at the call, with the message and the how-to-fix text of '
        'the rule', () async {
      const source =
          '''
$base
class Counter extends Notifier {
  Counter(this._repository) {
    _repository.changes.listen((_) => notify());
  }

  final Repository _repository;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, '_repository.changes.listen((_) => notify())'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a stream given to the constructor, in a class that declares a '
        'close, a listen in a method and in a closure, and a stream made by '
        'a method of another', () async {
      await expectReported(
        '''
$base
class Feed {
  Feed(Stream<int> numbers, this.repository) {
    numbers.listen(print);
  }

  final Repository repository;

  void watch() {
    repository.changes.where((value) => value > 0).listen(print);
    void later() {
      repository.changes.listen(print);
    }
    later();
  }

  Future<void> close() async {}
}
''',
        [
          ('numbers.listen(print)', 'numbers.listen(print)'),
          (
            'repository.changes.where((value) => value > 0).listen(print)',
            'repository.changes.where((value) => value > 0).listen(print)',
          ),
          (
            'repository.changes.listen(print)',
            'repository.changes.listen(print)',
          ),
        ],
      );
    });
  });

  group('subscription_never_cancelled is silent for', () {
    test('a subscription that is kept, a class without dispose or close, a '
        'listen of the project, and a function outside a class', () async {
      await expectReported('''
$base
class Kept extends Notifier {
  Kept(Repository repository) {
    _subscription = repository.changes.listen(print);
    _all.add(repository.changes.listen(print));
  }

  StreamSubscription<int>? _subscription;
  final List<StreamSubscription<int>> _all = [];

  @override
  void dispose() {
    _subscription?.cancel();
    for (final each in _all) {
      each.cancel();
    }
  }
}

class Forever {
  Forever(Repository repository) {
    repository.changes.listen(print);
  }
}

class Bus {
  void listen(void Function() callback) {}
}

class OwnListen extends Notifier {
  OwnListen(Bus bus) {
    bus.listen(() {});
  }
}

void main() {
  Repository().changes.listen(print);
}
''', []);
    });

    test('streams that end by themselves, a listen with an onDone, and a '
        'stream of a field the class closes, names in its dispose or is '
        'kept elsewhere', () async {
      await expectReported('''
$base
class Ending extends Notifier {
  Ending(Future<int> value, Repository repository, Repository kept) {
    Stream.value(1).listen(print);
    Stream.fromIterable([1, 2]).listen(print);
    value.asStream().listen(print);
    repository.changes.take(1).listen(print);
    repository.changes.listen(print, onDone: () {});
    _controller.stream.listen(print);
    _source.changes.listen(print);
    _held = kept;
    kept.changes.listen(print);
  }

  final _controller = StreamController<int>();
  final Repository _source = Repository();
  Repository? _held;

  @override
  void dispose() {
    _controller.close();
    print(_source);
    print(_held);
  }
}
''', []);
    });

    test('a stream of an object of dart:io', () async {
      await expectReported('''
import 'dart:io';
$base
class Runner extends Notifier {
  Runner(Process process) {
    process.stdout.listen(print);
  }
}
''', []);
    });

    test('a file on the test side of the project', () async {
      await expectReported(
        '''
$base
class Counter extends Notifier {
  Counter(Repository repository) {
    repository.changes.listen((_) => notify());
  }
}
''',
        [],
        placed: const Placed(path: 'test/counter_test.dart'),
      );
    });
  });
}
