import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import 'dispose_owned_resources_test.dart'
    show connectionIsDisposable, connectionTypes, stateWith;

/// The own-harness tests of the fix of `dispose_owned_resources`: source
/// before and after, as `assay fix` applies the fix at every violation of a
/// file. They state the same texts as the analyzer-host tests in
/// `dispose_owned_resources_fix_analyzer_host_test.dart` of the `assay`
/// package; the two files are kept in step.
void main() {
  const rule = DisposeOwnedResources();

  /// [source] as `assay fix` leaves it under the rule parameters
  /// [parameters], after it is asserted that the file still compiles and
  /// that the rule reports nothing in it.
  Future<String> fixedText(
    String source, {
    Map<String, Object?> parameters = const {},
  }) async {
    final text = await fixedSource(rule, source, parameters: parameters);
    expect(
      await violationsOf(rule, text, parameters: parameters),
      isEmpty,
      reason: text,
    );
    return text;
  }

  /// A State with the members [members], beside [declarations], as
  /// `assay fix` leaves it; see [fixedText].
  Future<String> fixed(
    String members, {
    String declarations = '',
    Map<String, Object?> parameters = const {},
  }) => fixedText(
    stateWith(members, declarations: declarations),
    parameters: parameters,
  );

  /// Asserts that the fix is available for none of the violations in
  /// [source], of which there is at least one, and that `assay fix` leaves
  /// the source as it is.
  Future<void> expectNoFixIn(
    String source, {
    Map<String, Object?> parameters = const {},
  }) async {
    final violations = await violationsOf(rule, source, parameters: parameters);
    expect(violations, isNotEmpty);
    expect(
      violations.map((violation) => violation.fixAvailable),
      everyElement(isFalse),
    );
    expect(await fixedSource(rule, source, parameters: parameters), source);
  }

  /// Asserts that the fix is available for none of the violations in a
  /// State with the members [members], of which there is at least one, and
  /// that `assay fix` leaves the State as it is.
  Future<void> expectNoFix(
    String members, {
    String declarations = '',
    Map<String, Object?> parameters = const {},
  }) => expectNoFixIn(
    stateWith(members, declarations: declarations),
    parameters: parameters,
  );

  group("the fix of dispose_owned_resources in assay's engine", () {
    test('is available for a controller that the State creates', () async {
      final violations = await violationsOf(
        rule,
        stateWith('  final _controller = TextEditingController();\n'),
      );

      expect(violations.single.fixAvailable, isTrue);
    });

    test('adds a dispose that releases the resource and then calls the '
        'inherited dispose, after the last field, where the State has no '
        'dispose and no initState', () async {
      expect(
        await fixed('''
  final _controller = TextEditingController();
'''),
        stateWith('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
'''),
      );
    });

    test('adds the dispose with no blank line after it before comments that '
        'stand apart from what follows them, and with one before comments '
        'that belong to the member after them', () async {
      expect(
        await fixed('''
  final _controller = TextEditingController();
  // final retries = 3;

'''),
        stateWith('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  // final retries = 3;

'''),
      );
      expect(
        await fixed('''
  final _controller = TextEditingController();
  // Shows the text that was typed last.
  void _show() {}
'''),
        stateWith('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Shows the text that was typed last.
  void _show() {}
'''),
      );
    });

    test('adds the dispose after initState, where the State has one, with a '
        'blank line on either side', () async {
      expect(
        await fixed('''
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _focus = FocusNode();
  }
  void _focusChanged() {}
'''),
        stateWith('''
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _focus = FocusNode();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _focusChanged() {}
'''),
      );
    });

    test('adds the dispose after the last of the methods of the life cycle '
        'that come before it', () async {
      expect(
        await fixed('''
  final _focus = FocusNode();

  @override
  void didUpdateWidget(Page oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  void _focusChanged() {}

  @override
  void deactivate() {
    super.deactivate();
  }
'''),
        stateWith('''
  final _focus = FocusNode();

  @override
  void didUpdateWidget(Page oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  void _focusChanged() {}

  @override
  void deactivate() {
    super.deactivate();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }
'''),
      );
    });

    test('adds the release before the call of the inherited dispose, with '
        'its indentation and above the comments before it, and changes '
        'nothing that is there', () async {
      expect(
        await fixed('''
  final _scroll = ScrollController();
  final _changes = ValueNotifier<int>(0);

  @override
  void dispose() {
    _changes.dispose();
    // Last, as the framework asks.
    super.dispose();
  }
'''),
        stateWith('''
  final _scroll = ScrollController();
  final _changes = ValueNotifier<int>(0);

  @override
  void dispose() {
    _changes.dispose();
    _scroll.dispose();
    // Last, as the framework asks.
    super.dispose();
  }
'''),
      );
    });

    test('releases two resources of different kinds in one dispose, in the '
        'order of their fields, a nullable one with ?. and a future that a '
        'release returns handed to unawaited', () async {
      expect(
        await fixed('''
  StreamSubscription<int>? _events;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _events = widget.events.listen((_) {});
  }
'''),
        stateWith('''
  StreamSubscription<int>? _events;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _events = widget.events.listen((_) {});
  }

  @override
  void dispose() {
    unawaited(_events?.cancel());
    _controller.dispose();
    super.dispose();
  }
'''),
      );
    });

    test('cancels a timer, closes a stream controller and disposes an '
        'animation controller that initState creates', () async {
      expect(
        await fixed('''
  Timer? _ticks;
  final _changes = StreamController<int>();
  late final AnimationController _animation;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(vsync: this);
    _ticks = Timer.periodic(Duration.zero, (_) {});
  }
'''),
        stateWith('''
  Timer? _ticks;
  final _changes = StreamController<int>();
  late final AnimationController _animation;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(vsync: this);
    _ticks = Timer.periodic(Duration.zero, (_) {});
  }

  @override
  void dispose() {
    _ticks?.cancel();
    unawaited(_changes.close());
    _animation.dispose();
    super.dispose();
  }
'''),
      );
    });

    test('calls the method that extra_disposables names for a type of the '
        "project's own", () async {
      expect(
        await fixed(
          '  final _connection = SecureConnection();\n',
          declarations: connectionTypes,
          parameters: connectionIsDisposable,
        ),
        stateWith('''
  final _connection = SecureConnection();

  @override
  void dispose() {
    _connection.shutDown();
    super.dispose();
  }
''', declarations: connectionTypes),
      );
    });

    test('adds the release after the last statement of a dispose that does '
        'not call the inherited one', () async {
      expect(
        await fixed('''
  final _controller = TextEditingController();
  int _count = 0;

  @override
  // ignore: must_call_super
  void dispose() {
    _count = 0;
  }
'''),
        stateWith('''
  final _controller = TextEditingController();
  int _count = 0;

  @override
  // ignore: must_call_super
  void dispose() {
    _count = 0;
    _controller.dispose();
  }
'''),
      );
    });

    test('leaves alone a resource that dispose releases under a name that '
        'says release, and releases the one it does not', () async {
      expect(
        await fixed('''
  final _first = TextEditingController();
  final _second = TextEditingController();

  @override
  void dispose() {
    _first.disposeSafely();
    super.dispose();
  }
''', declarations: _safeDispose),
        stateWith('''
  final _first = TextEditingController();
  final _second = TextEditingController();

  @override
  void dispose() {
    _first.disposeSafely();
    _second.dispose();
    super.dispose();
  }
''', declarations: _safeDispose),
      );
    });

    test('imports what it hands a future to, where the file does not show '
        'it', () async {
      expect(
        await fixedText(_showsOnlyTheController),
        _showsOnlyTheController
            .replaceFirst(
              'show StreamController;',
              'show StreamController, unawaited;',
            )
            .replaceFirst(
              '''
  final _changes = StreamController<int>();
''',
              '''
  final _changes = StreamController<int>();

  @override
  void dispose() {
    unawaited(_changes.close());
    super.dispose();
  }
''',
            ),
      );
    });

    test('hands a future to unawaited in a part, where its library makes '
        'unawaited visible', () async {
      const placed = Placed(
        path: 'lib/part.dart',
        beside: {'lib/library.dart': _libraryImportingAsync},
      );

      expect(
        await fixedSource(rule, _feedPart, placed: placed),
        _feedPart.replaceFirst(
          '''
  final _changes = StreamController<int>();
''',
          '''
  final _changes = StreamController<int>();

  @override
  void dispose() {
    unawaited(_changes.close());
    super.dispose();
  }
''',
        ),
      );
    });

    test('keeps the line breaks of a file written with CRLF', () async {
      final source = stateWith(
        '  final _controller = TextEditingController();\n',
      ).replaceAll('\n', '\r\n');

      expect(
        await fixedText(source),
        stateWith('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
''').replaceAll('\n', '\r\n'),
      );
    });

    test('does not release a resource whose violation a suppression hides, '
        'where it releases another one of the State', () async {
      final text = await fixedSource(
        rule,
        stateWith('''
  // The page that holds the field releases it.
  // ignore: dispose_owned_resources
  final _shared = TextEditingController();
  final _own = TextEditingController();
'''),
      );

      expect(
        text,
        stateWith('''
  // The page that holds the field releases it.
  // ignore: dispose_owned_resources
  final _shared = TextEditingController();
  final _own = TextEditingController();

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }
'''),
      );
    });
  });

  group('the fix of dispose_owned_resources is not available', () {
    test(
      'for a controller that is the widget when the widget has one',
      () async {
        await expectNoFix('''
  late final _controller = widget.controller ?? TextEditingController();
''');
      },
    );

    test('for a field that the State assigns in two places', () async {
      await expectNoFix('''
  TextEditingController? _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void didUpdateWidget(Page oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller = TextEditingController();
  }
''');
    });

    test('for a late field with an initializer, which a release in dispose '
        'would create there where nothing read it before', () async {
      await expectNoFix('''
  late final StreamSubscription<int> _events = widget.events.listen((_) {});
''');
      await expectNoFix('''
  late final _controller = TextEditingController();
''');
    });

    test('for a late field that is assigned outside initState, which '
        'dispose may read before it is assigned', () async {
      await expectNoFix('''
  late TextEditingController _controller;

  void start() {
    _controller = TextEditingController();
  }
''');
    });

    test('for a dispose written as an expression, and for one that is '
        'asynchronous', () async {
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  void dispose() => super.dispose();
''');
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  // ignore: avoid_void_async
  void dispose() async {
    super.dispose();
  }
''');
    });

    test('for a field that a name in dispose hides, and for one that dispose '
        'assigns', () async {
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    for (final _controller in <ChangeNotifier>[]) {
      _controller.removeListener(() {});
    }
    super.dispose();
  }
''');
      await expectNoFix('''
  Timer? _ticks = Timer(Duration.zero, () {});

  @override
  void dispose() {
    _ticks = null;
    super.dispose();
  }
''');
    });

    test('for a field on which dispose calls an extension method, which may '
        'release it under another name', () async {
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.tearDown();
    super.dispose();
  }
''', declarations: _tearDown);
    });

    test('for a resource of a State that a mixin of the project gives a '
        'dispose, which may release it', () async {
      await expectNoFixIn(_withMixinThatDisposes);
    });

    test('for a resource of a State whose superclass of the project declares '
        'a dispose, which may release it', () async {
      await expectNoFixIn(_withSuperclassThatDisposes);
    });

    test('for a resource of a State that a class of the same file extends, '
        'whose dispose may release it', () async {
      await expectNoFixIn(_withSubclassThatDisposes);
    });

    test('for a field that the State releases where dispose does not reach: '
        'in deactivate, in a callback, in a method that dispose hands on by '
        'its name', () async {
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  void deactivate() {
    _controller.dispose();
    super.deactivate();
  }
''');
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.delayed(Duration.zero, _controller.dispose));
  }
''');
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    scheduleMicrotask(_release);
    super.dispose();
  }

  void _release() {
    _controller.dispose();
  }
''');
    });

    test('for a field that the State reads under another name: through a '
        'getter, in another field, in a record', () async {
      await expectNoFix('''
  final _controller = TextEditingController();

  TextEditingController get _current => _controller;

  @override
  void dispose() {
    _current.dispose();
    super.dispose();
  }
''');
      await expectNoFix('''
  final _controller = TextEditingController();
  late final TextEditingController _alias = _controller;

  @override
  void dispose() {
    _alias.dispose();
    super.dispose();
  }
''');
      await expectNoFix('''
  final _controller = TextEditingController();

  @override
  void dispose() {
    final (taken,) = (_controller,);
    taken.dispose();
    super.dispose();
  }
''');
    });

    test('for a release that returns a future in a part, where its library '
        'does not make unawaited visible and the import would go into the '
        'library', () async {
      const placed = Placed(
        path: 'lib/part.dart',
        beside: {'lib/library.dart': _libraryShowingTheController},
      );
      final violations = await violationsOf(rule, _feedPart, placed: placed);

      expect(violations.single.fixAvailable, isFalse);
      expect(await fixedSource(rule, _feedPart, placed: placed), _feedPart);
    });

    test(
      'for a release that returns a future, where the file hides the '
      'unawaited of dart:async or declares an unawaited of its own',
      () async {
        await expectNoFixIn(_hidesUnawaited);
        await expectNoFixIn(_declaresUnawaited);
      },
    );

    test('for a type of the project whose release method extra_disposables '
        'names and the type does not have', () async {
      await expectNoFix(
        '  final _connection = Connection();\n',
        declarations: connectionTypes,
        parameters: const {
          'extra_disposables': {'Connection': 'release'},
        },
      );
    });
  });
}

/// An extension method that releases a change notifier under a name that
/// says so.
const _safeDispose = '''
extension SafeDispose on ChangeNotifier {
  void disposeSafely() => dispose();
}
''';

/// An extension method that releases a change notifier under a name that
/// does not say so.
const _tearDown = '''
extension TearDown on ChangeNotifier {
  void tearDown() => dispose();
}
''';

/// A State in a file that shows only `StreamController` of `dart:async`.
const _showsOnlyTheController = '''
import 'dart:async' show StreamController;

import 'package:flutter/widgets.dart';

class Feed extends StatefulWidget {
  const Feed({super.key});

  @override
  State<Feed> createState() => _FeedState();
}

class _FeedState extends State<Feed> {
  final _changes = StreamController<int>();

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// A State whose mixin, of the project, releases the controller that the
/// State creates, through the getter that the field overrides.
const _withMixinThatDisposes = '''
import 'package:flutter/material.dart';

mixin ControllerHolder<T extends StatefulWidget> on State<T> {
  TextEditingController get controller;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

class Page extends StatefulWidget {
  const Page({super.key});

  @override
  State<Page> createState() => PageState();
}

class PageState extends State<Page> with ControllerHolder<Page> {
  @override
  final controller = TextEditingController();

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// A State whose superclass, of the project, releases the controller that
/// the State creates, through the getter that the field overrides.
const _withSuperclassThatDisposes = '''
import 'package:flutter/material.dart';

abstract class OwningState<T extends StatefulWidget> extends State<T> {
  ChangeNotifier get owned;

  @override
  void dispose() {
    owned.dispose();
    super.dispose();
  }
}

class Page extends StatefulWidget {
  const Page({super.key});

  @override
  State<Page> createState() => PageState();
}

class PageState extends OwningState<Page> {
  @override
  final TextEditingController owned = TextEditingController();

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// A State that creates a controller, and a subclass of it whose dispose
/// releases the controller.
const _withSubclassThatDisposes = '''
import 'package:flutter/material.dart';

class Page extends StatefulWidget {
  const Page({super.key});

  @override
  State<Page> createState() => LastingPageState();
}

class PageState extends State<Page> {
  final controller = TextEditingController();

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class LastingPageState extends PageState {
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}
''';

/// A library that shows only `StreamController` of `dart:async`, and whose
/// part is [_feedPart].
const _libraryShowingTheController = '''
import 'dart:async' show StreamController;

import 'package:flutter/widgets.dart';

part 'part.dart';
''';

/// A library that imports `dart:async` whole, and whose part is
/// [_feedPart].
const _libraryImportingAsync = '''
import 'dart:async';

import 'package:flutter/widgets.dart';

part 'part.dart';
''';

/// A part, of a library named `library.dart`, that holds a State whose
/// stream controller is released by a call that returns a future.
const _feedPart = '''
part of 'library.dart';

class Feed extends StatefulWidget {
  const Feed({super.key});

  @override
  State<Feed> createState() => _FeedState();
}

class _FeedState extends State<Feed> {
  final _changes = StreamController<int>();

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// A State in a file that imports `dart:async` hiding `unawaited`.
const _hidesUnawaited = '''
import 'dart:async' hide unawaited;

import 'package:flutter/widgets.dart';

class Feed extends StatefulWidget {
  const Feed({super.key});

  @override
  State<Feed> createState() => _FeedState();
}

class _FeedState extends State<Feed> {
  final _changes = StreamController<int>();

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// A State in a file that declares an `unawaited` of its own.
const _declaresUnawaited = '''
import 'dart:async';

import 'package:flutter/widgets.dart';

class Feed extends StatefulWidget {
  const Feed({super.key});

  @override
  State<Feed> createState() => _FeedState();
}

class _FeedState extends State<Feed> {
  final _changes = StreamController<int>();

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// Records a future that nobody waits for.
void unawaited(Future<void>? future) {}
''';
