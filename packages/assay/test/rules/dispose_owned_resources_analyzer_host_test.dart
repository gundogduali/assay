import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// A widget and its State, with [members] as the members of the State before
/// its `build`, and [declarations] after the two classes. The first line of
/// [members] is line 17 of the source.
String stateWith(String members, {String declarations = ''}) =>
    '''
import 'dart:async';

import 'package:flutter/material.dart';

class Page extends StatefulWidget {
  const Page({super.key, required this.events, this.controller});

  final Stream<int> events;

  final TextEditingController? controller;

  @override
  State<Page> createState() => PageState();
}

class PageState extends State<Page> with SingleTickerProviderStateMixin {
$members
  @override
  Widget build(BuildContext context) => const SizedBox();
}

$declarations
''';

/// The number of lines of [stateWith] before the members it is given.
const linesBefore = 16;

/// A resource type of a project's own, released by `shutDown`, and a
/// subtype of it.
const connectionTypes = '''
class Connection {
  void shutDown() {}
}

class SecureConnection extends Connection {}
''';

/// The rule parameters of a project that names [connectionTypes].
const connectionIsDisposable = <String, Object?>{
  'extra_disposables': {'Connection': 'shutDown'},
};

/// A change notifier of a project's own.
const modelType = '''
class Model extends ChangeNotifier {}
''';

/// A function that releases what it is given, and one that gives a
/// resource.
const helperFunctions = '''
void release(ChangeNotifier notifier) => notifier.dispose();

TextEditingController makeController() => TextEditingController();
''';

/// A subscription type that is released by a `dispose` of its own, and
/// extension methods on a change notifier: two that release it and one
/// that does not.
const otherReleases = '''
class Subscriptions implements StreamSubscription<Never> {
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

extension Releases on ChangeNotifier {
  void disposeSafely() => dispose();

  void safeDispose() => dispose();

  void markDisposed() {}
}
''';

/// A class that is no State and has a resource.
const formClass = '''
class Form {
  final controller = TextEditingController();
}
''';

/// The analyzer-host tests of `dispose_owned_resources`. They state the same
/// places as the own-harness tests in `dispose_owned_resources_test.dart`; the
/// two files are kept in step.
void main() {
  const rule = DisposeOwnedResources();

  /// The range of the name [name] of a field, at [column] of line [line] of
  /// the members given to [stateWith].
  ViolationRange at(int line, int column, String name) => ViolationRange(
    startLine: linesBefore + line,
    startColumn: column,
    endLine: linesBefore + line,
    endColumn: column + name.length,
  );

  /// Asserts that the rule reports a State with the members [members],
  /// beside the [declarations], at exactly [places], under the rule
  /// parameters [parameters] over its defaults.
  Future<void> expectViolations(
    String members,
    List<ViolationRange> places, {
    String declarations = '',
    Map<String, Object?> parameters = const {},
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(
      stateWith(members, declarations: declarations),
      places,
    ),
    parameters: SetRuleParameters(values: parameters),
  );

  group('dispose_owned_resources reports in the analyzer host', () {
    test('a controller that a State creates and never releases, at the '
        'name of its field, with the message and the how-to-fix text of the '
        'rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          stateWith('''
  final controller = TextEditingController();
'''),
          [at(1, 9, 'controller')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a focus node, a scroll controller, a value notifier, a stream '
        'controller, an animation controller, a subscription and a timer '
        'that are never released', () async {
      await expectViolations(
        '''
  final focusNode = FocusNode();
  final scrollController = ScrollController();
  final selected = ValueNotifier<int>(0);
  final changes = StreamController<int>();
  late final AnimationController animation;
  late final StreamSubscription<int> subscription;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    animation = AnimationController(vsync: this);
    subscription = widget.events.listen(print);
    timer = Timer.periodic(const Duration(seconds: 1), (timer) {});
  }
''',
        [
          at(1, 9, 'focusNode'),
          at(2, 9, 'scrollController'),
          at(3, 9, 'selected'),
          at(4, 9, 'changes'),
          at(5, 34, 'animation'),
          at(6, 38, 'subscription'),
          at(7, 10, 'timer'),
        ],
      );
    });

    test('the resource that a dispose which releases another one leaves '
        'out', () async {
      await expectViolations(
        '''
  final first = TextEditingController();
  final second = TextEditingController();

  @override
  void dispose() {
    first.dispose();
    super.dispose();
  }
''',
        [at(2, 9, 'second')],
      );
    });

    test('a resource that is released only where dispose does not get '
        'to', () async {
      await expectViolations(
        '''
  Timer? timer;

  void restart() {
    timer?.cancel();
    timer = Timer(const Duration(seconds: 1), () {});
  }

  @override
  void dispose() {
    super.dispose();
  }
''',
        [at(1, 10, 'timer')],
      );
    });

    test('a resource that dispose uses and does not release', () async {
      await expectViolations(
        '''
  final controller = TextEditingController();
  Timer? timer;

  void changed() {
    timer = Timer(const Duration(seconds: 1), () {});
  }

  @override
  void initState() {
    super.initState();
    controller.addListener(changed);
  }

  @override
  void dispose() {
    controller.removeListener(changed);
    timer = null;
    super.dispose();
  }
''',
        [at(1, 9, 'controller'), at(2, 10, 'timer')],
      );
    });

    test('a resource that the State creates only when none is handed '
        'in', () async {
      await expectViolations(
        '''
  late final TextEditingController controller =
      widget.controller ?? TextEditingController();
  FocusNode? focusNode;

  void attach(FocusNode? given) {
    focusNode = given != null ? given : (FocusNode()..requestFocus());
  }
''',
        [at(1, 36, 'controller'), at(3, 14, 'focusNode')],
      );
    });

    test('a resource that an initializer of the constructor creates', () async {
      await expectViolations(
        '''
  PageState() : focusNode = FocusNode();

  final FocusNode focusNode;
''',
        [at(3, 19, 'focusNode')],
      );
    });

    test('a resource that a constructor call written as a dot shorthand '
        'creates', () async {
      await expectViolations(
        '''
  final TextEditingController controller = .new();
  late final FocusNode focusNode;
  TextEditingController? named;

  @override
  void initState() {
    super.initState();
    focusNode = .new();
    named = .fromValue(null);
  }
''',
        [at(1, 31, 'controller'), at(2, 24, 'focusNode'), at(3, 26, 'named')],
      );
    });

    test("a change notifier of the project's own", () async {
      await expectViolations(
        '''
  final model = Model();
''',
        [at(1, 9, 'model')],
        declarations: modelType,
      );
    });

    test('a resource on which dispose calls only what does not say release: '
        'a method that holds a release word inside another word, and a '
        'method of the sink of a stream controller that closes '
        'nothing', () async {
      await expectViolations(
        '''
  final changes = StreamController<int>();
  final controller = TextEditingController();

  @override
  void dispose() {
    changes.sink.toString();
    controller.markDisposed();
    super.dispose();
  }
''',
        [at(1, 9, 'changes'), at(2, 9, 'controller')],
        declarations: otherReleases,
      );
    });

    test('a resource of a type that extra_disposables names, and of a '
        'subtype of it', () async {
      await expectViolations(
        '''
  final connection = Connection();
  final secure = SecureConnection();
  Connection? spare;

  @override
  void initState() {
    super.initState();
    spare = Connection();
  }

  @override
  void dispose() {
    spare?.shutDown();
    super.dispose();
  }
''',
        [at(1, 9, 'connection'), at(2, 9, 'secure')],
        declarations: connectionTypes,
        parameters: connectionIsDisposable,
      );
    });
  });

  group('dispose_owned_resources does not report in the analyzer host', () {
    test('a resource that dispose releases', () async {
      await expectViolations('''
  final controller = TextEditingController();
  final focusNode = FocusNode();
  final changes = StreamController<int>();
  late final AnimationController animation;
  StreamSubscription<int>? subscription;
  Timer? timer;

  void changed() {}

  @override
  void initState() {
    super.initState();
    animation = AnimationController(vsync: this);
    subscription = widget.events.listen(print);
    timer = Timer(const Duration(seconds: 1), changed);
  }

  @override
  void dispose() {
    timer?.cancel();
    subscription!.cancel();
    animation.dispose();
    changes.close();
    this.focusNode.dispose();
    controller
      ..removeListener(changed)
      ..dispose();
    super.dispose();
  }
''', const []);
    });

    test('a resource that dispose releases by another method that says '
        'release than the one of its type: the dispose of a subscription '
        'type that has one, the close of the sink of a stream controller, '
        'an extension method named after dispose', () async {
      await expectViolations(
        '''
  final subscriptions = Subscriptions();
  final changes = StreamController<int>();
  final events = StreamController<int>();
  final controller = TextEditingController();
  final focusNode = FocusNode();

  @override
  void dispose() {
    subscriptions.dispose();
    changes.sink.close();
    this.events.sink.close();
    controller.disposeSafely();
    focusNode.safeDispose();
    super.dispose();
  }
''',
        const [],
        declarations: otherReleases,
      );
    });

    test('a resource that a method which dispose calls releases', () async {
      await expectViolations('''
  final controller = TextEditingController();
  Timer? timer;

  void start() {
    timer = Timer(const Duration(seconds: 1), () {});
  }

  void stop() {
    timer?.cancel();
    timer = null;
  }

  void tearDown() {
    stop();
    controller.dispose();
  }

  @override
  void dispose() {
    this.tearDown();
    super.dispose();
  }
''', const []);
    });

    test('a resource that is handed in from outside: of the widget, an '
        'argument of the constructor, an argument of a method', () async {
      await expectViolations('''
  PageState([this.focusNode]);

  final FocusNode? focusNode;
  late final TextEditingController? controller = widget.controller;
  ScrollController? scrollController;

  void attach(ScrollController given) {
    scrollController = given;
  }
''', const []);
    });

    test('a resource that a call of a function gives, which may own '
        'it', () async {
      await expectViolations(
        '''
  late final TextEditingController controller = makeController();
''',
        const [],
        declarations: helperFunctions,
      );
    });

    test('a resource that dispose hands on: in a list, to a local variable, '
        'as an argument, or as the method that releases it', () async {
      await expectViolations(
        '''
  final first = TextEditingController();
  final second = TextEditingController();
  final third = FocusNode();
  final fourth = ScrollController();
  Timer? timer = Timer(const Duration(seconds: 1), () {});

  @override
  void dispose() {
    for (final controller in [first, second]) {
      controller.dispose();
    }
    final running = timer;
    if (running != null) running.cancel();
    release(third);
    Future<void>.value().whenComplete(fourth.dispose);
    super.dispose();
  }
''',
        const [],
        declarations: helperFunctions,
      );
    });

    test('a resource that is not a field of its own: a local variable, a '
        'timer that is not kept, the elements of a list, a static '
        'field', () async {
      await expectViolations('''
  static final shared = ValueNotifier<int>(0);
  final controllers = [TextEditingController(), TextEditingController()];

  void later() {
    Timer(const Duration(seconds: 1), () {});
    final controller = TextEditingController();
    print(controller.text);
  }
''', const []);
    });

    test('a field of a type that is no resource, also one of the project '
        'that extra_disposables does not name', () async {
      await expectViolations(
        '''
  final key = GlobalKey<PageState>();
  final items = <int>[];
  final connection = Connection();
''',
        const [],
        declarations: connectionTypes,
      );
    });

    test('a resource of a type that extra_disposables names, released by '
        'the method it names', () async {
      await expectViolations(
        '''
  final connection = Connection();

  @override
  void dispose() {
    connection.shutDown();
    super.dispose();
  }
''',
        const [],
        declarations: connectionTypes,
        parameters: connectionIsDisposable,
      );
    });

    test('a resource of a class that is no State', () async {
      await expectViolations(
        '''
  final key = GlobalKey<PageState>();
''',
        const [],
        declarations: formClass,
      );
    });

    test('anything in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
import 'dart:async';

class State {
  void dispose() {}
}

class Clock extends State {
  Timer? timer;

  void start() {
    timer = Timer(const Duration(seconds: 1), () {});
  }
}
''', const []),
      );
    });
  });
}
