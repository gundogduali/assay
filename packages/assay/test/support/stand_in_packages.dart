/// The stand-in packages, for the tests of the analyzer host: what a test
/// resolves in place of a package that cannot be among the packages of
/// assay itself, such as Flutter.
///
/// They are the ones assay's own rule-test harness resolves against, read
/// from where that harness keeps them, so that both hosts resolve one source
/// against the same declarations. The rule-testing package of the analyzer
/// brings a Flutter package of its own; it has no text controller, no focus
/// node, no scroll controller and no change notifier, and its animation
/// controller cannot be created or released, so the tests do not use it.
library;

import 'dart:io';

import 'package:analyzer/file_system/file_system.dart' show Folder;
import 'package:path/path.dart' as p;

import 'workspace.dart';

/// The files of every stand-in package: for the name of each package, the
/// text of each of its files by the path relative to the root of the
/// package, with forward slashes.
final Map<String, Map<String, String>> standInPackages = {
  for (final package in _packageDirectories())
    p.basename(package.path): {
      for (final file in _filesBelow(package))
        p.posix.joinAll(p.split(p.relative(file.path, from: package.path))):
            file.readAsStringSync(),
    },
};

List<Directory> _packageDirectories() =>
    Directory(
        p.join(
          workspacePackages()['assay_cli'] ?? '',
          'test',
          'fixtures',
          'stand_in_packages',
        ),
      ).listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

List<File> _filesBelow(Directory directory) =>
    directory.listSync(recursive: true).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

/// Adds to the `dart:async` of the mock SDK below [sdkRoot] what code that
/// owns resources uses and the mock SDK leaves out: the periodic timer, the
/// members by which a timer is cancelled and asked whether it still runs,
/// and the stream controller.
///
/// The mock SDK is source in the file system of the test, and nothing has
/// read it before the first file is resolved.
///
/// Throws a [StateError] when the mock SDK does not declare its timer the
/// way this function knows it, which a new version of the rule-testing
/// package can bring about.
void addResourceTypesToMockSdk(Folder sdkRoot) {
  final library = sdkRoot
      .getFolder('lib')
      .getFolder('async')
      .getFile('async.dart');
  final source = library.readAsStringSync();
  if (!source.contains(_timerHead) || source.contains(_streamControllerName)) {
    throw StateError(
      'The dart:async of the mock SDK is not the one the members of a '
      'timer and the stream controller are added to.',
    );
  }
  library.writeAsStringSync(
    '${source.replaceFirst(_timerHead, '$_timerHead\n$_timerMembers')}\n'
    '$_streamController',
  );
}

const _timerHead = 'abstract interface class Timer {';

const _timerMembers = '''
  external factory Timer.periodic(
    Duration duration,
    void Function(Timer timer) callback,
  );

  void cancel();

  bool get isActive;
''';

const _streamControllerName = 'StreamController';

const _streamController =
    '''
abstract interface class $_streamControllerName<T> implements StreamSink<T> {
  external factory $_streamControllerName({
    void Function()? onListen,
    void Function()? onCancel,
    bool sync = false,
  });

  external factory $_streamControllerName.broadcast({
    void Function()? onListen,
    void Function()? onCancel,
    bool sync = false,
  });

  Stream<T> get stream;

  StreamSink<T> get sink;

  bool get isClosed;

  void add(T event);

  Future<void> close();
}
''';
