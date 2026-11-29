import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidLate();

  /// A violation that covers [name], the name of a variable, which starts at
  /// [line]:[column].
  Matcher reportedAt(int line, int column, String name) => isViolationOf(
    'avoid_late',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + name.length,
    ),
  );

  group('avoid_late declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'avoid_late');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter allow_final, false by default', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'allow_final'],
      );

      final allowFinal = rule.parameterSchema.find('allow_final');
      expect(allowFinal, isA<BoolRuleParameter>());
      expect(allowFinal?.defaultValue, isFalse);
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'avoid_late');
    });
  });

  group('avoid_late reports', () {
    test('a private field that nothing in its library assigns with the '
        'message that says so, whether something reads it or not, and a '
        'private field assigned in a part and a public field with the '
        'message of the rule', () async {
      final violations = await violationsOf(
        rule,
        r'''
part 'setup.dart';

class Session {
  late String _token;
  late String _user;
  late String name;
  late String _read;

  String describe() => '$_user $name $_read';
}
''',
        placed: const Placed(
          beside: {
            'lib/setup.dart': '''
part of 'source.dart';

void setUp(Session session) => session._user = 'me';
''',
          },
        ),
      );

      expect(violations, [
        reportedAt(4, 15, '_token'),
        reportedAt(5, 15, '_user'),
        reportedAt(6, 15, 'name'),
        reportedAt(7, 15, '_read'),
      ]);
      expect(violations.map((violation) => violation.message), [
        AvoidLate.unassignedMessage,
        rule.message,
        rule.message,
        AvoidLate.unassignedMessage,
      ]);
      expect(AvoidLate.unassignedMessage, isNot(contains('\n')));
    });

    test('a late field with no initializer, at its name, with the message '
        'and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
class Session {
  late String token;
}
''');

      expect(violations, [reportedAt(2, 15, 'token')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a late top-level variable, a late static field and a late local '
        'variable', () async {
      final violations = await violationsOf(rule, '''
late int counter;

class Registry {
  static late Registry instance;
}

int twice(int value) {
  late int result;
  result = value * 2;
  return result;
}
''');

      expect(violations, [
        reportedAt(1, 10, 'counter'),
        reportedAt(4, 24, 'instance'),
        reportedAt(8, 12, 'result'),
      ]);
    });

    test('a late final variable with no initializer', () async {
      final violations = await violationsOf(rule, '''
late final int limit;

class Page {
  late final String title;
}
''');

      expect(violations, [
        reportedAt(1, 16, 'limit'),
        reportedAt(4, 21, 'title'),
      ]);
    });

    test('each variable of one declaration that has no initializer', () async {
      final violations = await violationsOf(rule, '''
late int first, second = 2, third;
''');

      expect(violations, [
        reportedAt(1, 10, 'first'),
        reportedAt(1, 29, 'third'),
      ]);
    });

    test('a late variable that is declared with var or with no type', () async {
      final violations = await violationsOf(rule, '''
late var pending;

class Cache {
  late final entries;
}
''');

      expect(violations, [
        reportedAt(1, 10, 'pending'),
        reportedAt(4, 14, 'entries'),
      ]);
    });

    test('a late final variable when allow_final is false', () async {
      final violations = await violationsOf(
        rule,
        '''
late final int limit;

class Page {
  late final String title;
}
''',
        parameters: {'allow_final': false},
      );

      expect(violations, [
        reportedAt(1, 16, 'limit'),
        reportedAt(4, 21, 'title'),
      ]);
    });

    test(
      'a late variable that is not final when allow_final is true',
      () async {
        final violations = await violationsOf(
          rule,
          '''
late int counter;

late final int limit;
''',
          parameters: {'allow_final': true},
        );

        expect(violations, [reportedAt(1, 10, 'counter')]);
      },
    );
  });

  group('avoid_late does not report', () {
    test('a late variable with an initializer', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a variable with no initializer that is not late', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a late final variable with no initializer when allow_final is '
        'true', () async {
      final violations = await violationsOf(
        rule,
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
        parameters: {'allow_final': true},
      );

      expect(violations, isEmpty);
    });

    test('the word in a name, a string or a comment', () async {
      final violations = await violationsOf(rule, '''
// A late variable is checked at run time.

/// Whether the delivery is late.
const lateLabel = 'late';

bool isLate(String late) => late == lateLabel;
''');

      expect(violations, isEmpty);
    });
  });

  /// The violations at the names of the late variables [names] of
  /// [source], in this order.
  List<Matcher> reportedAtNames(String source, List<String> names) => [
    for (final name in names)
      if (lateNameIn(source, name) case (:final line, :final column))
        reportedAt(line, column, name),
  ];

  /// The violations of the rule in [source], in a project that uses
  /// Flutter, under [parameters] over the defaults.
  Future<List<ResultViolation>> inFlutterProject(
    String source, {
    Map<String, Object?> parameters = const {},
  }) => violationsOf(
    rule,
    source,
    parameters: parameters,
    placed: const Placed(usesFlutter: true),
  );

  group('avoid_late does not report a late field of a State that initState '
      'assigns unconditionally', () {
    test('three late final fields that initState assigns after calling '
        'the initState it overrides', () async {
      expect(await inFlutterProject(codeScreen), isEmpty);
    });

    test('fields assigned before the initState it overrides is called, on '
        'this, with a cascade on the value and in a chained '
        'assignment', () async {
      expect(await inFlutterProject(assignedBeforeSuper), isEmpty);
    });

    test('a field that initState assigns twice', () async {
      expect(await inFlutterProject(assignedTwice), isEmpty);
    });

    test('a field of a State that extends a base class and a mixin of the '
        'project', () async {
      expect(await inFlutterProject(throughBaseClass), isEmpty);
    });

    test('the late fields of a mixin on State that its own initState '
        'assigns', () async {
      expect(await inFlutterProject(mixinOnState), isEmpty);
    });

    test('a late field of a mixin on a base class of the project that '
        'extends State', () async {
      expect(await inFlutterProject(mixinThroughBaseClass), isEmpty);
    });

    test('a field that is not final when allow_final is true, and a final '
        'one', () async {
      final violations = await inFlutterProject(
        finalAndNot,
        parameters: {'allow_final': true},
      );

      expect(violations, reportedAtNames(finalAndNot, ['_changes']));
    });
  });

  group('avoid_late still reports', () {
    test('a late field of a State that is assigned in '
        'didChangeDependencies, in build, in a callback or in a local '
        'function', () async {
      expect(
        await inFlutterProject(assignedElsewhere),
        reportedAtNames(assignedElsewhere, [
          '_inChanges',
          '_inBuild',
          '_inCallback',
          '_inLocalFunction',
        ]),
      );
    });

    test('a late field that initState assigns inside an if, a loop, a '
        'switch or a try, with ??= or after a statement that can '
        'return', () async {
      expect(
        await inFlutterProject(assignedConditionally),
        reportedAtNames(assignedConditionally, [
          '_inIf',
          '_inLoop',
          '_inSwitch',
          '_inTry',
          '_ifNull',
          '_afterReturn',
        ]),
      );
    });

    test('a late field that a method assigns which initState calls', () async {
      expect(
        await inFlutterProject(assignedInCalledMethod),
        reportedAtNames(assignedInCalledMethod, ['_controller']),
      );
    });

    test('a static late field of a State and a late field of its base '
        'class, both assigned in its initState', () async {
      expect(
        await inFlutterProject(staticAndInherited),
        reportedAtNames(staticAndInherited, ['_shared', '_inherited']),
      );
    });

    test('a late field that an asynchronous initState assigns', () async {
      expect(
        await inFlutterProject(assignedAsynchronously),
        reportedAtNames(assignedAsynchronously, ['_controller']),
      );
    });

    test('a late field that a method named initState assigns in a class '
        'that is no State of Flutter, with Flutter and without', () async {
      final expected = reportedAtNames(ownInitState, ['_title', '_label']);

      expect(await inFlutterProject(ownInitState), expected);
      expect(await violationsOf(rule, ownInitState), expected);
    });

    test('the late fields of a State that initState does not assign, when '
        'allow_final is false', () async {
      expect(
        await inFlutterProject(finalAndNot),
        reportedAtNames(finalAndNot, ['_changes', '_focus']),
      );
    });

    test('a late field that a method named initState assigns in a mixin '
        'that is not on a State of Flutter', () async {
      expect(
        await inFlutterProject(mixinNotOnState),
        reportedAtNames(mixinNotOnState, ['_label', '_title']),
      );
    });

    test('a late field of a mixin on State that its initState does not '
        'assign unconditionally, a static one, one that only the State '
        'assigns, and one that an asynchronous initState assigns', () async {
      expect(
        await inFlutterProject(mixinAssignedElsewhere),
        reportedAtNames(mixinAssignedElsewhere, [
          '_inChanges',
          '_inIf',
          '_afterReturn',
          '_shared',
          '_inState',
          '_inAsync',
        ]),
      );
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
