import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// A widget and its State, with [members] as the members of the State after
/// its fields, and [declarations] after the two classes. The first line of
/// [members] is line 31 of the source.
String stateWith(String members, {String declarations = ''}) =>
    '''
import 'dart:async';

import 'package:flutter/material.dart';

Future<int> load() async => 0;

FutureOr<int> loadOrGive() => 0;

external T find<T>();

class Repository {
  Future<int> fetch() async => 0;
}

class Page extends StatefulWidget {
  const Page({super.key, this.onLoad});

  final Future<void> Function()? onLoad;

  @override
  State<Page> createState() => PageState();
}

class PageState extends State<Page> with SingleTickerProviderStateMixin {
  final controller = TextEditingController();
  final repository = Repository();
  TextEditingController? ownController;
  Future<int>? future;
  int count = 0;

$members
}

$declarations
''';

/// The number of lines of [stateWith] before the members it is given.
const linesBefore = 30;

/// A change notifier of a project's own.
const modelType = '''
class Model extends ChangeNotifier {}
''';

/// The analyzer-host tests of `no_side_effects_in_build`. They state the same
/// places as the own-harness tests in `no_side_effects_in_build_test.dart`;
/// the two files are kept in step.
void main() {
  const rule = NoSideEffectsInBuild();

  /// The range of [text], which starts at [column] of line [line] of a
  /// source.
  ViolationRange inSource(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// The range of [text], which starts at [column] of line [line] of the
  /// members given to [stateWith].
  ViolationRange at(int line, int column, String text) =>
      inSource(linesBefore + line, column, text);

  /// Asserts that the rule reports a State with the members [members],
  /// beside the [declarations], at exactly [places].
  Future<void> expectViolations(
    String members,
    List<ViolationRange> places, {
    String declarations = '',
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(
      stateWith(members, declarations: declarations),
      places,
    ),
  );

  group('no_side_effects_in_build reports in the analyzer host', () {
    test('a controller that build creates, at the name of its constructor, '
        'at warning severity, with a message and a how-to-fix text that '
        'speak of the controller', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          stateWith('''
  @override
  Widget build(BuildContext context) {
    final field = TextEditingController();
    return TextField(controller: field);
  }
'''),
          [at(3, 19, 'TextEditingController')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.warning);
        expect(diagnostic.message, contains('creates a controller'));
        expect(diagnostic.correctionMessage, contains("'dispose'"));
      });
    });

    test('a controller that build creates as an argument, and one it creates '
        'with a named constructor', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(controller: TextEditingController(text: 'name')),
      TextField(controller: TextEditingController.fromValue(null)),
    ],
  );
''',
        [
          at(4, 29, 'TextEditingController'),
          at(5, 29, 'TextEditingController.fromValue'),
        ],
      );
    });

    test('a focus node, a scroll controller, a value notifier, an animation '
        'controller, a stream controller and a change notifier of the '
        "project's own that build creates", () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    final focusNode = FocusNode();
    final scrollController = ScrollController();
    final selected = ValueNotifier<int>(0);
    final animation = AnimationController(vsync: this);
    final changes = StreamController<int>();
    final model = Model();
    return const SizedBox();
  }
''',
        [
          at(3, 23, 'FocusNode'),
          at(4, 30, 'ScrollController'),
          at(5, 22, 'ValueNotifier<int>'),
          at(6, 23, 'AnimationController'),
          at(7, 21, 'StreamController<int>'),
          at(8, 19, 'Model'),
        ],
        declarations: modelType,
      );
    });

    test('a controller that build assigns to a field with no condition, one '
        'behind ?? and a future that ??= gives a local variable', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    ownController = TextEditingController();
    final shown = ownController ?? TextEditingController();
    Future<int>? pending;
    pending ??= load();
    return TextField(controller: shown);
  }
''',
        [
          at(3, 21, 'TextEditingController'),
          at(4, 36, 'TextEditingController'),
          at(6, 17, 'load'),
        ],
      );
    });

    test('a future that ??= assigns to an entry of a map in a local '
        'variable', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    final pending = <int, Future<int>>{};
    pending[1] ??= load();
    return const SizedBox();
  }
''',
        [at(4, 20, 'load')],
      );
    });

    test('a controller in a local variable that is then assigned to a '
        'field, where no condition decides on its creation, and one under a '
        'condition whose variable no field takes', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    final created = TextEditingController();
    ownController ??= created;
    if (count > 0) {
      final spare = TextEditingController();
      return TextField(controller: spare);
    }
    return const SizedBox();
  }
''',
        [
          at(3, 21, 'TextEditingController'),
          at(6, 21, 'TextEditingController'),
        ],
      );
    });

    test('a future that build starts by calling a function, at the name of '
        'the function, at warning severity, with a message and a how-to-fix '
        'text that speak of the future', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          stateWith('''
  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
    future: load(),
    builder: (context, snapshot) => const SizedBox(),
  );
'''),
          [at(3, 13, 'load')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.warning);
        expect(diagnostic.message, contains('starts a future'));
        expect(diagnostic.correctionMessage, contains("'initState'"));
      });
    });

    test('a future that build starts by calling a method, a function that '
        'the widget holds, a function in a local variable, or a constructor '
        'of Future that runs something', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    final fetched = repository.fetch();
    widget.onLoad?.call();
    final loading = widget.onLoad ?? load;
    final started = loading();
    final later = Future<void>.delayed(const Duration(seconds: 1));
    final computed = Future(() => 1);
    Future.microtask(() => count);
    return const SizedBox();
  }
''',
        [
          at(3, 32, 'fetch'),
          at(4, 20, 'call'),
          at(6, 21, 'loading'),
          at(7, 19, 'Future<void>.delayed'),
          at(8, 22, 'Future'),
          at(9, 5, 'Future.microtask'),
        ],
      );
    });

    test('a controller and a future that are created under a condition and '
        'used there', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    if (count > 0) {
      return FutureBuilder<int>(
        future: load(),
        builder: (context, snapshot) => const SizedBox(),
      );
    }
    return Column(
      children: [
        if (count == 0) TextField(controller: TextEditingController()),
      ],
    );
  }
''',
        [at(5, 17, 'load'), at(11, 47, 'TextEditingController')],
      );
    });

    test('a future that build starts and then calls then on, once, at the '
        'call that starts it', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    load().then((value) => count = value).whenComplete(() {});
    return const SizedBox();
  }
''',
        [at(3, 5, 'load')],
      );
    });

    test('an async function literal that build calls where it stands, at '
        'the word async, and nothing inside it', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    () async {
      count = await load();
      setState(() {});
    }();
    return const SizedBox();
  }
''',
        [at(3, 8, 'async')],
      );
    });

    test('a setState that build calls, bare and on this, at the word '
        'setState, at warning severity, with a message and a how-to-fix '
        'text that speak of the call', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          stateWith('''
  @override
  Widget build(BuildContext context) {
    setState(() {
      count++;
    });
    this.setState(() {});
    return const SizedBox();
  }
'''),
          [at(3, 5, 'setState'), at(6, 10, 'setState')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).first;
        expect(diagnostic.severity, Severity.warning);
        expect(diagnostic.message, contains("'setState'"));
        expect(diagnostic.message, contains('throws'));
        expect(diagnostic.correctionMessage, contains('callback'));
      });
    });

    test('a side effect in a function inside build that returns a widget: '
        'a builder callback, the callback of map, a local function', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    Widget field() => TextField(controller: TextEditingController());
    return Column(
      children: [
        Builder(
          builder: (context) {
            setState(() {});
            return field();
          },
        ),
        ListView.builder(
          itemBuilder: (context, index) => TextField(focusNode: FocusNode()),
        ),
        ...['a', 'b'].map((name) {
          load();
          return Text(name);
        }),
      ],
    );
  }
''',
        [
          at(3, 45, 'TextEditingController'),
          at(8, 13, 'setState'),
          at(13, 65, 'FocusNode'),
          at(16, 11, 'load'),
        ],
      );
    });

    test('a side effect in a function literal that build calls where it '
        'stands', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    final total = () {
      setState(() {});
      return count;
    }();
    return SizedBox(width: total.toDouble());
  }
''',
        [at(4, 7, 'setState')],
      );
    });

    test('a side effect in a method of the class that build calls on the '
        'object itself, directly or through another one', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) => Column(children: [_form()]);

  Widget _form() {
    this._prepare();
    return TextField(controller: TextEditingController());
  }

  void _prepare() {
    future = load();
  }
''',
        [at(6, 34, 'TextEditingController'), at(10, 14, 'load')],
      );
    });

    test('a side effect in a method that build calls under a condition in '
        'one place and under none in another', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    if (count > 0) _prepare();
    _prepare();
    return const SizedBox();
  }

  void _prepare() {
    future = load();
  }
''',
        [at(9, 14, 'load')],
      );
    });

    test('what an async method that build calls does up to its first await, '
        'and nothing after it', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    _refresh();
    return const SizedBox();
  }

  Future<void> _refresh() async {
    setState(() => count = 0);
    final loaded = await repository.fetch();
    setState(() => count = loaded);
    future = load();
  }
''',
        [at(3, 5, '_refresh'), at(8, 5, 'setState'), at(9, 37, 'fetch')],
      );
    });

    test('a setState before the first await of an async method whose call '
        'is left to a condition', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    if (count == 0) _refresh();
    return const SizedBox();
  }

  Future<void> _refresh() async {
    setState(() => count = 1);
    count = await repository.fetch();
  }
''',
        [at(8, 5, 'setState')],
      );
    });

    test('a controller that a method returns, where build uses the call '
        'where it stands, and one that a method whose call is left to a '
        'condition creates and does not return', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    ownController ??= _createBeside();
    return Column(
      children: [if (count > 0) TextField(controller: _create())],
    );
  }

  TextEditingController _create() => TextEditingController();

  TextEditingController _createBeside() {
    final spare = TextEditingController();
    return TextEditingController(text: spare.text);
  }
''',
        [
          at(9, 38, 'TextEditingController'),
          at(12, 19, 'TextEditingController'),
        ],
      );
    });

    test('a side effect in the build of a StatelessWidget', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(
          '''
import 'package:flutter/widgets.dart';

Future<int> load() async => 0;

class Label extends StatelessWidget {
  const Label({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = TextEditingController();
    load();
    return const SizedBox();
  }
}
''',
          [inSource(10, 24, 'TextEditingController'), inSource(11, 5, 'load')],
        ),
      );
    });

    test('a side effect in the build of a mixin on State, and in the build '
        'of a widget that builds with more than the context', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(
          '''
import 'package:flutter/widgets.dart';

mixin Busy<T extends StatefulWidget> on State<T> {
  @override
  Widget build(BuildContext context) {
    setState(() {});
    return const SizedBox();
  }
}

abstract class ScopedWidget extends StatefulWidget {
  const ScopedWidget({super.key});

  Widget build(BuildContext context, Object scope);

  @override
  State<ScopedWidget> createState() => ScopedState();
}

class ScopedState extends State<ScopedWidget> {
  @override
  Widget build(BuildContext context) => widget.build(context, this);
}

class Profile extends ScopedWidget {
  const Profile({super.key});

  @override
  Widget build(BuildContext context, Object scope) {
    final controller = TextEditingController();
    return const SizedBox();
  }
}
''',
          [
            inSource(6, 5, 'setState'),
            inSource(30, 24, 'TextEditingController'),
          ],
        ),
      );
    });
  });

  group('no_side_effects_in_build does not report in the analyzer host', () {
    test('the same code inside a callback that build only passes on, such '
        'as the handler of a tap', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () async {
      final field = TextEditingController();
      count = await load();
      setState(() {});
      field.dispose();
    },
    child: TextField(onChanged: (text) => setState(() {})),
  );
''', const []);
    });

    test('a controller and a future that were created elsewhere and that '
        'build only reads', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(controller: controller),
      Text(controller.text),
      FutureBuilder<int>(
        future: future,
        builder: (context, snapshot) => const SizedBox(),
      ),
    ],
  );
''', const []);
    });

    test('a controller and a future that ??= assigns to a field', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) {
    future ??= load();
    ownController ??= (TextEditingController()..text = 'name');
    return const SizedBox();
  }
''', const []);
    });

    test('a controller and a future that ??= assigns to an entry of a map '
        'that a field holds', () async {
      await expectViolations('''
  final controllers = <int, TextEditingController>{};
  Map<int, Future<int>>? futures;

  @override
  Widget build(BuildContext context) {
    final first = _controllerFor(1);
    final loaded = this.futures![7] ??= load();
    return TextField(controller: first);
  }

  TextEditingController _controllerFor(int index) =>
      controllers[index] ??= TextEditingController();
''', const []);
    });

    test('a controller that is one side of ?? in the value that ??= assigns '
        'to a field, in build and in a method of the class whose call is '
        'left to a condition', () async {
      await expectViolations('''
  TextEditingController? other;

  @override
  Widget build(BuildContext context) {
    ownController ??= find<TextEditingController?>() ?? TextEditingController();
    other ??= _givenOrOwn();
    return const SizedBox();
  }

  TextEditingController _givenOrOwn() =>
      find<TextEditingController?>() ?? TextEditingController();
''', const []);
    });

    test('a controller and a future that are assigned to a field inside an '
        'if statement', () async {
      await expectViolations('''
  bool isReady = false;

  @override
  Widget build(BuildContext context) {
    if (ownController == null) {
      ownController = TextEditingController();
    }
    if (!isReady) {
      isReady = true;
      future = repository.fetch();
    }
    return const SizedBox();
  }
''', const []);
    });

    test('a controller and a future that are created under a condition as '
        'the value of a local variable which is then assigned to a field, '
        'in build and in a method that is called under a condition', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) {
    if (ownController == null) {
      final created = TextEditingController();
      created.addListener(_changed);
      ownController = created;
    }
    if (count == 0) _start();
    return const SizedBox();
  }

  void _start() {
    final started = load();
    future ??= started;
  }

  void _changed() {}
''', const []);
    });

    test('a future that is assigned to a field after an if statement that '
        'returns', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) {
    _prepare();
    return const SizedBox();
  }

  void _prepare() {
    if (future != null) return;
    future = load();
  }
''', const []);
    });

    test('a future that nothing takes and a condition decides on: inside '
        'an if statement, in a case of a switch, and in a method that is '
        'called under a condition', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) {
    if (count == 0) {
      load();
      unawaited(repository.fetch().then((value) => count = value));
    }
    switch (count) {
      case 1:
        load();
    }
    return Column(children: [if (count > 1) _more()]);
  }

  Widget _more() {
    load();
    return const SizedBox();
  }
''', const []);
    });

    test('a controller that a method assigns to a field, where build calls '
        'the method under a condition', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) {
    if (ownController == null) _prepare();
    return const SizedBox();
  }

  void _prepare() {
    ownController = TextEditingController();
  }
''', const []);
    });

    test('what an async method of the class does, where its call is left to '
        'a condition: the future is assigned to a field with ??=, or '
        'nothing takes it under a condition', () async {
      await expectViolations('''
  bool isStarted = false;

  @override
  Widget build(BuildContext context) {
    future ??= _load();
    if (!isStarted) {
      isStarted = true;
      _refresh();
    }
    return const SizedBox();
  }

  Future<int> _load() async {
    final loaded = await repository.fetch();
    return loaded;
  }

  Future<void> _refresh() async {
    final first = repository.fetch();
    final loaded = await first;
    if (!mounted) return;
    setState(() => count = loaded);
  }
''', const []);
    });

    test('a future and a controller that a method of the class returns, '
        'where its call is left to a condition: the value is assigned to a '
        'field with ??= or inside an if statement', () async {
      await expectViolations('''
  TextEditingController? other;

  @override
  Widget build(BuildContext context) {
    future ??= _fetch();
    ownController ??= _create();
    if (other == null) {
      other = _createListening();
    }
    return const SizedBox();
  }

  Future<int> _fetch() => repository.fetch();

  TextEditingController _create() =>
      TextEditingController(text: 'name')..addListener(_changed);

  TextEditingController _createListening() {
    final created = TextEditingController();
    created.addListener(_changed);
    return created;
  }

  void _changed() {}
''', const []);
    });

    test('a call that gives a future and is not declared to return one, a '
        'call that may give a value, a future that is done, a call that is '
        'declared to return a subtype of Future, and a call on a future '
        'that was started elsewhere', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    final found = find<Future<int>>();
    final given = loadOrGive();
    final done = Future.value(1);
    final failed = Future<int>.error('no');
    future?.then((value) => count = value);
    final logged = found.logged();
    startJob().then((value) => count = value);
    final both = Future.wait([found, done]);
    return const SizedBox();
  }
''',
        declarations: '''
extension Logged<T> on Future<T> {
  Future<T> logged() => this;
}

abstract class Job implements Future<int> {
  @override
  Future<R> then<R>(
    FutureOr<R> Function(int value) onValue, {
    Function? onError,
  });
}

external Job startJob();
''',
        const [],
      );
    });

    test('a side effect outside build: in initState, and in a method that '
        'build passes on and does not call', () async {
      await expectViolations('''
  @override
  void initState() {
    super.initState();
    ownController = TextEditingController();
    future = load();
  }

  void _submit() {
    load();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => GestureDetector(onTap: _submit);
''', const []);
    });

    test('a side effect in a function inside build that returns no widget '
        'and is not called where it stands', () async {
      await expectViolations('''
  @override
  Widget build(BuildContext context) {
    void prepare() {
      load();
    }

    prepare();
    ['a', 'b'].forEach((name) => load());
    return const SizedBox();
  }
''', const []);
    });

    test('a call of something else that is named setState, and a '
        'constructor call of a class that is no controller', () async {
      await expectViolations(
        '''
  @override
  Widget build(BuildContext context) {
    final search = SearchController();
    void setState(void Function() update) => update();
    setState(search.search);
    return Builder(builder: (context) => const Text('done'));
  }
''',
        declarations: '''
class SearchController {
  void search() {}
}
''',
        const [],
      );
    });

    test('a build method of a class that is no widget, and a function that '
        'returns a widget', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:flutter/widgets.dart';

class Report {
  Widget build(BuildContext context) {
    final controller = TextEditingController();
    return const SizedBox();
  }
}

Widget makeField() {
  final controller = TextEditingController();
  return const SizedBox();
}
''', const []),
      );
    });

    test('anything in a package that does not use Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: false),
        (host) => host.assertViolations('''
class Widget {
  const Widget();
}

class BuildContext {}

abstract class StatelessWidget extends Widget {
  const StatelessWidget();

  Widget build(BuildContext context);
}

class ChangeNotifier {}

class TextEditingController extends ChangeNotifier {}

Future<int> load() async => 0;

class Label extends StatelessWidget {
  const Label();

  void setState(void Function() update) => update();

  @override
  Widget build(BuildContext context) {
    final controller = TextEditingController();
    load();
    setState(() {});
    return const Widget();
  }
}
''', const []),
      );
    });
  });
}
