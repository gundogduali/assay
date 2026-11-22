import 'package:analyzer/dart/analysis/results.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import 'support/analyzer_host.dart';
import 'support/stand_in_packages.dart';

/// A small widget with its state, which owns one resource of each kind and
/// releases each. The test of the stand-in packages in assay's own harness
/// resolves the same source.
const _widgetWithState = '''
import 'dart:async';

import 'package:flutter/material.dart';

class Search extends StatefulWidget {
  const Search({super.key, required this.changes});

  final Stream<String> changes;

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  final _events = StreamController<String>.broadcast();
  late final AnimationController _animation;
  late final StreamSubscription<String> _subscription;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _subscription = widget.changes.listen((text) {
      if (mounted) setState(() => _controller.text = text);
    });
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) => _events.add('tick'),
    );
  }

  Future<void> _submit() async {
    await _animation.forward();
    if (!context.mounted) return;
    setState(_controller.clear);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _subscription.cancel();
    _animation.dispose();
    _events.close();
    _scrollController.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      controller: _scrollController,
      shrinkWrap: true,
      children: [
        TextField(controller: _controller, focusNode: _focusNode),
        GestureDetector(onTap: _submit, child: Text(_controller.text)),
      ],
    ),
  );
}
''';

void main() {
  // Any rule serves: the tests look at what the analyzer itself reports.
  const rule = AvoidNonNullAssertion();

  group('the stand-in packages in the analyzer host', () {
    test('let a small widget with a State resolve without a diagnostic in a '
        'project that uses Flutter', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: true),
        (host) async {
          expect(await host.diagnosticsOf(_widgetWithState), isEmpty);
        },
      );
    });

    test('resolve without a diagnostic themselves, each of their '
        'libraries', () async {
      await inAnalyzerHost(
        rule,
        against: const ResolvedAgainst(usesFlutter: true),
        (host) async {
          // The packages are outside the project of the test, so the analyzer
          // is asked for them in the session that resolved a file of it.
          await host.diagnosticsOf(_widgetWithState);
          final session = host.result.session;

          for (final MapEntry(key: package, value: files)
              in standInPackages.entries) {
            // A stand-in package has a pubspec besides its libraries, by
            // which a fixture project on disk takes it by path.
            for (final file in files.keys.where(
              (file) => file.endsWith('.dart'),
            )) {
              final path = host.convertPath(
                '${host.standInPackageRoot(package)}/$file',
              );

              expect(
                await session.getErrors(path),
                isA<ErrorsResult>().having(
                  (result) => result.diagnostics,
                  'diagnostics',
                  isEmpty,
                ),
                reason: path,
              );
            }
          }
        },
      );
    });

    test('are not among the packages of a project that does not use '
        'Flutter', () async {
      await inAnalyzerHost(rule, (host) async {
        final diagnostics = await host.diagnosticsOf(_widgetWithState);

        expect(
          diagnostics.map(
            (diagnostic) => diagnostic.diagnosticCode.lowerCaseName,
          ),
          contains('uri_does_not_exist'),
        );
      });
    });
  });
}
