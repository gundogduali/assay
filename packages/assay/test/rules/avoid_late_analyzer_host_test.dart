import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `avoid_late`. They state the same places as the
/// own-harness tests in `avoid_late_test.dart`; the two files are kept in
/// step.
void main() {
  const rule = AvoidLate();

  /// The range of [name], the name of a variable, which starts at
  /// [line]:[column].
  ViolationRange at(int line, int column, String name) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + name.length,
  );

  /// Asserts that the rule reports [source] at exactly [places], under the
  /// rule parameters [parameters] over its defaults.
  Future<void> expectViolations(
    String source,
    List<ViolationRange> places, {
    Map<String, Object?> parameters = const {},
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(source, places),
    parameters: SetRuleParameters(values: parameters),
  );

  group('avoid_late reports in the analyzer host', () {
    test('a late field with no initializer, at its name, at info severity, '
        'with the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
class Session {
  late String token;
}
''',
          [at(2, 15, 'token')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a late top-level variable, a late static field and a late local '
        'variable', () async {
      await expectViolations(
        '''
late int counter;

class Registry {
  static late Registry instance;
}

int twice(int value) {
  late int result;
  result = value * 2;
  return result;
}
''',
        [at(1, 10, 'counter'), at(4, 24, 'instance'), at(8, 12, 'result')],
      );
    });

    test('a late final variable with no initializer', () async {
      await expectViolations(
        '''
late final int limit;

class Page {
  late final String title;
}
''',
        [at(1, 16, 'limit'), at(4, 21, 'title')],
      );
    });

    test('each variable of one declaration that has no initializer', () async {
      await expectViolations(
        '''
late int first, second = 2, third;
''',
        [at(1, 10, 'first'), at(1, 29, 'third')],
      );
    });

    test('a late variable that is declared with var or with no type', () async {
      await expectViolations(
        '''
late var pending;

class Cache {
  late final entries;
}
''',
        [at(1, 10, 'pending'), at(4, 14, 'entries')],
      );
    });

    test('a late final variable when allow_final is false', () async {
      await expectViolations(
        '''
late final int limit;

class Page {
  late final String title;
}
''',
        [at(1, 16, 'limit'), at(4, 21, 'title')],
        parameters: {'allow_final': false},
      );
    });

    test(
      'a late variable that is not final when allow_final is true',
      () async {
        await expectViolations(
          '''
late int counter;

late final int limit;
''',
          [at(1, 10, 'counter')],
          parameters: {'allow_final': true},
        );
      },
    );
  });

  group('avoid_late does not report in the analyzer host', () {
    test('a late variable with an initializer', () async {
      await expectViolations('''
late final int limit = compute();

late int counter = 0;

class Page {
  late final String title = 'Home';

  static late final Page home = Page();
}

int compute() {
  late final value = 21 * 2;
  return value;
}
''', const []);
    });

    test('a variable with no initializer that is not late', () async {
      await expectViolations('''
int? counter;

class Page {
  Page(this.title);

  final String title;

  String? subtitle;

  static Page? home;
}

int twice(int value) {
  int result;
  result = value * 2;
  return result;
}
''', const []);
    });

    test('a late final variable with no initializer when allow_final is '
        'true', () async {
      await expectViolations(
        '''
late final int limit;

class Page {
  late final String title;

  static late final Page home;
}

int compute() {
  late final int value;
  value = 42;
  return value;
}
''',
        const [],
        parameters: {'allow_final': true},
      );
    });

    test('the word in a name, a string or a comment', () async {
      await expectViolations('''
// A late variable is checked at run time.

/// Whether the delivery is late.
const lateLabel = 'late';

bool isLate(String late) => late == lateLabel;
''', const []);
    });
  });

  /// The ranges of the names of the late variables [names] of [source], in
  /// this order.
  List<ViolationRange> atNames(String source, List<String> names) => [
    for (final name in names)
      if (lateNameIn(source, name) case (:final line, :final column))
        at(line, column, name),
  ];

  /// Asserts that the rule reports [source] at exactly the names of the
  /// late variables [names], in a project that uses Flutter, under
  /// [parameters] over the defaults.
  Future<void> expectInFlutterProject(
    String source,
    List<String> names, {
    Map<String, Object?> parameters = const {},
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(source, atNames(source, names)),
    parameters: SetRuleParameters(values: parameters),
    against: const ResolvedAgainst(usesFlutter: true),
  );

  group('avoid_late does not report in the analyzer host a late field of a '
      'State that initState assigns unconditionally', () {
    test('three late final fields that initState assigns after calling '
        'the initState it overrides', () async {
      await expectInFlutterProject(codeScreen, const []);
    });

    test('fields assigned before the initState it overrides is called, on '
        'this, with a cascade on the value and in a chained '
        'assignment', () async {
      await expectInFlutterProject(assignedBeforeSuper, const []);
    });

    test('a field that initState assigns twice', () async {
      await expectInFlutterProject(assignedTwice, const []);
    });

    test('a field of a State that extends a base class and a mixin of the '
        'project', () async {
      await expectInFlutterProject(throughBaseClass, const []);
    });

    test('the late fields of a mixin on State that its own initState '
        'assigns', () async {
      await expectInFlutterProject(mixinOnState, const []);
    });

    test('a late field of a mixin on a base class of the project that '
        'extends State', () async {
      await expectInFlutterProject(mixinThroughBaseClass, const []);
    });

    test('a field that is not final when allow_final is true, and a final '
        'one', () async {
      await expectInFlutterProject(
        finalAndNot,
        ['_changes'],
        parameters: {'allow_final': true},
      );
    });
  });

  group('avoid_late still reports in the analyzer host', () {
    test('a late field of a State that is assigned in '
        'didChangeDependencies, in build, in a callback or in a local '
        'function', () async {
      await expectInFlutterProject(assignedElsewhere, [
        '_inChanges',
        '_inBuild',
        '_inCallback',
        '_inLocalFunction',
      ]);
    });

    test('a late field that initState assigns inside an if, a loop, a '
        'switch or a try, with ??= or after a statement that can '
        'return', () async {
      await expectInFlutterProject(assignedConditionally, [
        '_inIf',
        '_inLoop',
        '_inSwitch',
        '_inTry',
        '_ifNull',
        '_afterReturn',
      ]);
    });

    test('a late field that a method assigns which initState calls', () async {
      await expectInFlutterProject(assignedInCalledMethod, ['_controller']);
    });

    test('a static late field of a State and a late field of its base '
        'class, both assigned in its initState', () async {
      await expectInFlutterProject(staticAndInherited, [
        '_shared',
        '_inherited',
      ]);
    });

    test('a late field that an asynchronous initState assigns', () async {
      await expectInFlutterProject(assignedAsynchronously, ['_controller']);
    });

    test('a late field that a method named initState assigns in a class '
        'that is no State of Flutter, with Flutter and without', () async {
      const names = ['_title', '_label'];

      await expectInFlutterProject(ownInitState, names);
      await expectViolations(ownInitState, atNames(ownInitState, names));
    });

    test('the late fields of a State that initState does not assign, when '
        'allow_final is false', () async {
      await expectInFlutterProject(finalAndNot, ['_changes', '_focus']);
    });

    test('a late field that a method named initState assigns in a mixin '
        'that is not on a State of Flutter', () async {
      await expectInFlutterProject(mixinNotOnState, ['_label', '_title']);
    });

    test('a late field of a mixin on State that its initState does not '
        'assign unconditionally, a static one, one that only the State '
        'assigns, and one that an asynchronous initState assigns', () async {
      await expectInFlutterProject(mixinAssignedElsewhere, [
        '_inChanges',
        '_inIf',
        '_afterReturn',
        '_shared',
        '_inState',
        '_inAsync',
      ]);
    });
  });
}

/// A widget and its State, `PageState`, which extends [base] and has
/// [members] as its members before its `build`, whose body is [buildBody].
/// [declarations] follow the two classes.
String stateWith(
  String members, {
  String base = 'State<Page>',
  String buildBody = 'return const SizedBox();',
  String declarations = '',
}) =>
    '''
import 'package:flutter/material.dart';

class Page extends StatefulWidget {
  const Page({super.key});

  @override
  State<Page> createState() => PageState();
}

class PageState extends $base {
$members
  @override
  Widget build(BuildContext context) {
    $buildBody
  }
}
$declarations''';

/// The State of a screen that opens something by a code: three late fields
/// that its initState assigns after calling the initState it overrides.
const codeScreen = '''
import 'package:flutter/material.dart';

class OpenWithCodeCubit {}

abstract final class BaseContainer {
  static OpenWithCodeCubit openWithCodeCubit() => OpenWithCodeCubit();
}

class _OpenWithCodeContextProvider extends StatefulWidget {
  const _OpenWithCodeContextProvider();

  @override
  State<_OpenWithCodeContextProvider> createState() =>
      _OpenWithCodeContextProviderState();
}

class _OpenWithCodeContextProviderState
    extends State<_OpenWithCodeContextProvider> {
  late final OpenWithCodeCubit _openWithCodeCubit;
  late final GlobalKey<State<StatefulWidget>> _formKey;
  late final TextEditingController _codeController;

  @override
  void initState() {
    super.initState();
    _openWithCodeCubit = BaseContainer.openWithCodeCubit();
    _formKey = GlobalKey<State<StatefulWidget>>();
    _codeController = TextEditingController();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// Late fields that the initState of a State assigns before it calls the
/// initState it overrides: by a bare name, on `this`, with a cascade on the
/// value, and two in one chained assignment.
final String assignedBeforeSuper = stateWith('''
  late String _label;
  late final FocusNode _focus;
  late final TextEditingController _controller;
  late ScrollController _first;
  late ScrollController _second;

  @override
  void initState() {
    _label = 'Code';
    this._focus = FocusNode();
    _controller = TextEditingController()..addListener(_changed);
    _first = _second = ScrollController();
    super.initState();
  }

  void _changed() {}
''');

/// A late field that the initState of a State assigns twice.
final String assignedTwice = stateWith('''
  late int _count;

  @override
  void initState() {
    super.initState();
    _count = 0;
    _count = 1;
  }
''');

/// A late field of a State that extends a base class of the project, which
/// extends Flutter's State with a mixin of the project.
final String throughBaseClass = stateWith(
  '''
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }
''',
  base: 'BaseState<Page>',
  declarations: '''

mixin Tracking<T extends StatefulWidget> on State<T> {}

abstract class BaseState<T extends StatefulWidget> extends State<T>
    with Tracking<T> {}
''',
);

/// Late fields of a State that are assigned in didChangeDependencies, in
/// build, in a callback that initState hands on and in a local function of
/// initState.
final String assignedElsewhere = stateWith(
  '''
  late final TextEditingController _inChanges;
  late final FocusNode _inBuild;
  late final ScrollController _inCallback;
  late final TextEditingController _inLocalFunction;

  @override
  void initState() {
    super.initState();
    _later(() {
      _inCallback = ScrollController();
    });
    void assign() {
      _inLocalFunction = TextEditingController();
    }

    assign();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inChanges = TextEditingController();
  }

  void _later(VoidCallback callback) => callback();
''',
  buildBody: '''
_inBuild = FocusNode();
    return const SizedBox();''',
);

/// Late fields that the initState of a State assigns only on some paths:
/// inside an `if`, a loop, a `switch` and a `try`, with `??=`, and after a
/// statement that can return.
final String assignedConditionally = stateWith('''
  late final TextEditingController _inIf;
  late final FocusNode _inLoop;
  late final ScrollController _inSwitch;
  late final TextEditingController _inTry;
  late TextEditingController _ifNull;
  late final ScrollController _afterReturn;

  @override
  void initState() {
    super.initState();
    if (widget.key == null) {
      _inIf = TextEditingController();
    }
    for (var i = 0; i < 1; i++) {
      _inLoop = FocusNode();
    }
    switch (widget.key) {
      case null:
        _inSwitch = ScrollController();
      default:
        break;
    }
    try {
      _inTry = TextEditingController();
    } finally {}
    _ifNull ??= TextEditingController();
    if (!mounted) return;
    _afterReturn = ScrollController();
  }
''');

/// A late field of a State that a method assigns which initState calls.
final String assignedInCalledMethod = stateWith('''
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _setUp();
  }

  void _setUp() {
    _controller = TextEditingController();
  }
''');

/// A static late field of a State, and a late field of its base class, that
/// the initState of the State assigns.
final String staticAndInherited = stateWith(
  '''
  static late TextEditingController _shared;

  @override
  void initState() {
    super.initState();
    _shared = TextEditingController();
    _inherited = FocusNode();
  }
''',
  base: 'BaseState<Page>',
  declarations: '''

abstract class BaseState<T extends StatefulWidget> extends State<T> {
  late FocusNode _inherited;
}
''',
);

/// A late field of a State that an asynchronous initState assigns.
final String assignedAsynchronously = stateWith('''
  late final TextEditingController _controller;

  @override
  void initState() async {
    super.initState();
    _controller = TextEditingController();
  }
''');

/// A class of plain Dart, and a project's own class named State, each with
/// a method named initState that assigns a late field.
const ownInitState = '''
class Form {
  late final String _title;

  void initState() {
    _title = 'Code';
  }

  String get title => _title;
}

abstract class State {
  void initState() {}
}

class PageState extends State {
  late final String _label;

  @override
  void initState() {
    super.initState();
    _label = 'Code';
  }

  String get label => _label;
}
''';

/// Late fields of a State, one final and two not, of which initState
/// assigns one that is not final.
final String finalAndNot = stateWith('''
  late int _count;
  late int _changes;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _count = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _changes = 1;
  }
''');

/// A mixin on Flutter's State with two late fields that its own initState
/// assigns, mixed into the State of a view.
const mixinOnState = '''
import 'dart:async';

import 'package:flutter/material.dart';

class ResolveOpenWithCodeUseCase {}

abstract final class BaseContainer {
  static ResolveOpenWithCodeUseCase get resolveOpenWithCodeUseCase =>
      ResolveOpenWithCodeUseCase();
}

class HomeView extends StatefulWidget {
  const HomeView({super.key, required this.links});

  final Stream<String> links;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> with _HomeViewMixin {
  @override
  Widget build(BuildContext context) => const SizedBox();
}

mixin _HomeViewMixin on State<HomeView> {
  late final ResolveOpenWithCodeUseCase _resolveOpenWithCodeUseCase;
  late final StreamSubscription<String> _subscription;

  @override
  void initState() {
    super.initState();
    _resolveOpenWithCodeUseCase = BaseContainer.resolveOpenWithCodeUseCase;
    _subscription = widget.links.listen(_handleOpenWithCode);
  }

  void _handleOpenWithCode(String code) {}
}
''';

/// A late field of a mixin on a base class of the project, which extends
/// Flutter's State, that the initState of the mixin assigns.
final String mixinThroughBaseClass = stateWith(
  '',
  base: 'BaseState<Page> with _Focusing<Page>',
  declarations: '''

abstract class BaseState<T extends StatefulWidget> extends State<T> {}

mixin _Focusing<T extends StatefulWidget> on BaseState<T> {
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _focus = FocusNode();
  }
}
''',
);

/// Late fields that a method named initState assigns in a mixin with no on
/// clause and in a mixin on a class of plain Dart.
const mixinNotOnState = '''
import 'package:flutter/material.dart';

mixin Loading {
  late final String _label;

  void initState() {
    _label = 'Code';
  }

  String get label => _label;
}

class Form {
  void initState() {}
}

mixin Titled on Form {
  late final String _title;

  @override
  void initState() {
    super.initState();
    _title = 'Code';
  }

  String get title => _title;
}
''';

/// Late fields of mixins on Flutter's State that their initState does not
/// assign unconditionally: in didChangeDependencies, inside an if, after a
/// statement that can return, a static one, one that only the initState of
/// the State it is mixed into assigns, and one of a mixin whose initState
/// is asynchronous.
final String mixinAssignedElsewhere = stateWith(
  '''
  @override
  void initState() {
    super.initState();
    _inState = FocusNode();
  }
''',
  base: 'State<Page> with _Fields, _AsyncSetUp',
  declarations: '''

mixin _Fields on State<Page> {
  late final TextEditingController _inChanges;
  late final FocusNode _inIf;
  late final ScrollController _afterReturn;
  static late TextEditingController _shared;
  late final FocusNode _inState;

  @override
  void initState() {
    super.initState();
    if (widget.key == null) {
      _inIf = FocusNode();
    }
    _shared = TextEditingController();
    if (!mounted) return;
    _afterReturn = ScrollController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inChanges = TextEditingController();
  }
}

mixin _AsyncSetUp on State<Page> {
  late final ScrollController _inAsync;

  @override
  void initState() async {
    super.initState();
    _inAsync = ScrollController();
  }
}
''',
);

/// Where the name of the late variable [name] starts in [source]: on the
/// first line that declares a late variable of that name.
({int line, int column}) lateNameIn(String source, String name) {
  final lines = source.split('\n');
  final declaration = RegExp('\\blate\\b.* ${RegExp.escape(name)}\\b');
  final index = lines.indexWhere(declaration.hasMatch);
  final line = lines[index];
  return (line: index + 1, column: line.lastIndexOf(' $name') + 2);
}
