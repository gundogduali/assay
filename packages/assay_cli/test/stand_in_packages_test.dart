import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/memory_project.dart';
import 'support/stand_in_packages.dart';

/// A small widget with its state, which owns one resource of each kind and
/// releases each. The test of the stand-in packages in the analyzer host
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
  /// The diagnostics the analyzer has for the file at the absolute [path] of
  /// [project].
  Future<List<Diagnostic>> diagnosticsAt(Project project, String path) async =>
      (await project.resolve(path)).diagnostics;

  group('the stand-in packages', () {
    test('hold Flutter', () {
      expect(standInPackages.keys, contains('flutter'));
      expect(
        standInPackages['flutter']?.keys,
        containsAll(['lib/widgets.dart', 'lib/material.dart']),
      );
    });

    test('let a small widget with a State resolve without a diagnostic in a '
        'memory project that uses Flutter', () async {
      final project = memoryProject({
        'lib/search.dart': _widgetWithState,
      }, usesFlutter: true);
      addTearDown(project.dispose);

      expect(
        await diagnosticsAt(project, project.absolutePath('lib/search.dart')),
        isEmpty,
      );
    });

    test('resolve without a diagnostic themselves, each of their '
        'libraries', () async {
      final project = memoryProject(const {}, usesFlutter: true);
      addTearDown(project.dispose);

      for (final MapEntry(key: package, value: files)
          in standInPackages.entries) {
        // A stand-in package has a pubspec besides its libraries, by which
        // a fixture project on disk takes it by path.
        for (final file in files.keys.where((file) => file.endsWith('.dart'))) {
          final path = p.join(
            standInPackageRoot(package),
            p.joinAll(p.posix.split(file)),
          );

          expect(await diagnosticsAt(project, path), isEmpty, reason: path);
        }
      }
    });

    test('are no files of the memory project that uses them', () {
      final project = memoryProject({
        'lib/search.dart': _widgetWithState,
      }, usesFlutter: true);
      addTearDown(project.dispose);

      expect(project.dartFiles().map(project.relativePath), [
        'lib/search.dart',
      ]);
    });

    test('are not among the packages of a memory project that does not use '
        'Flutter', () async {
      final project = memoryProject({'lib/search.dart': _widgetWithState});
      addTearDown(project.dispose);

      final diagnostics = await diagnosticsAt(
        project,
        project.absolutePath('lib/search.dart'),
      );

      expect(
        diagnostics.map(
          (diagnostic) => diagnostic.diagnosticCode.lowerCaseName,
        ),
        contains('uri_does_not_exist'),
      );
    });
  });
}
