import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// The case of `no_side_effects_in_build` beside a controller, a future and
/// a `setState`: a stream made anew for a `StreamBuilder` while the widget
/// is built.
void main() {
  const rule = NoSideEffectsInBuild();

  /// A widget whose build is [build], with a repository of streams, and
  /// [declarations] after it.
  String widgetWith(String build, {String declarations = ''}) =>
      '''
import 'dart:async';

import 'package:flutter/widgets.dart';

class Repository {
  Stream<int> watch() => Stream.value(1);

  Stream<int> get changes => Stream.value(2);

  final StreamController<int> controller = StreamController<int>();
}

T pick<T>(T Function() make) => make();

class Page extends StatelessWidget {
  const Page({super.key, required this.repository, required this.stream});

  final Repository repository;

  final Stream<int> stream;

$build
}

$declarations
''';

  /// A violation that covers [text] in [source].
  Matcher reportedAt(String source, String text, {int occurrence = 0}) =>
      isViolationOf(
        'no_side_effects_in_build',
        rangeOfText(source, text, occurrence: occurrence),
      );

  group('no_side_effects_in_build reports a stream made for a builder of '
      'streams', () {
    test('by a call of a method that gives a stream, at its name, with a '
        'message and a how-to-fix text that speak of the stream', () async {
      final source = widgetWith('''
  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: repository.watch(),
    builder: (context, snapshot) => const SizedBox(),
  );
''');
      final violations = await violationsOf(rule, source);

      expect(violations, [reportedAt(source, 'watch', occurrence: 1)]);
      expect(violations.single.message, contains('makes a new stream'));
      expect(violations.single.message, isNot(contains('\n')));
      expect(violations.single.howToFix, contains("'initState'"));
      expect(violations.single.howToFix, isNot(contains('\n')));
    });

    test('by a call on a stream, by a constructor, inside a builder and in '
        'a widget that extends StreamBuilder', () async {
      final source = widgetWith(
        '''
  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => Column(
      children: [
        StreamBuilder<int>(
          stream: stream.map((value) => value * 2),
          builder: (context, snapshot) => const SizedBox(),
        ),
        StreamBuilder<int>(
          stream: Stream.periodic(const Duration(seconds: 1), (tick) => tick),
          builder: (context, snapshot) => const SizedBox(),
        ),
        Counter(stream: repository.watch()),
      ],
    ),
  );
''',
        declarations: '''
class Counter extends StreamBuilder<int> {
  Counter({super.key, required super.stream})
    : super(builder: (context, snapshot) => const SizedBox());
}
''',
      );

      expect(await violationsOf(rule, source), [
        reportedAt(source, 'map'),
        reportedAt(source, 'Stream.periodic'),
        reportedAt(source, 'watch', occurrence: 1),
      ]);
    });
  });

  group('no_side_effects_in_build does not report a stream', () {
    test('read from a field, a getter or a controller, nor one built '
        'outside of build, in a handler', () async {
      final source = widgetWith('''
  @override
  Widget build(BuildContext context) => Column(
    children: [
      StreamBuilder<int>(
        stream: stream,
        builder: (context, snapshot) => const SizedBox(),
      ),
      StreamBuilder<int>(
        stream: repository.changes,
        builder: (context, snapshot) => const SizedBox(),
      ),
      StreamBuilder<int>(
        stream: repository.controller.stream,
        builder: (context, snapshot) => const SizedBox(),
      ),
      GestureDetector(
        onTap: () => StreamBuilder<int>(
          stream: repository.watch(),
          builder: (context, snapshot) => const SizedBox(),
        ),
      ),
    ],
  );
''');

      expect(await violationsOf(rule, source), isEmpty);
    });

    test('of a constant creation, of a call whose declaration returns a type '
        'parameter, nor one that a widget other than a builder of streams '
        'takes', () async {
      final source = widgetWith(
        '''
  @override
  Widget build(BuildContext context) => Column(
    children: [
      StreamBuilder<int>(
        stream: const Stream<int>.empty(),
        builder: (context, snapshot) => const SizedBox(),
      ),
      StreamBuilder<int>(
        stream: pick(repository.watch),
        builder: (context, snapshot) => const SizedBox(),
      ),
      Listener(stream: repository.watch()),
    ],
  );
''',
        declarations: '''
class Listener extends StatelessWidget {
  const Listener({super.key, required this.stream});

  final Stream<int> stream;

  @override
  Widget build(BuildContext context) => const SizedBox();
}
''',
      );

      expect(await violationsOf(rule, source), isEmpty);
    });
  });
}
