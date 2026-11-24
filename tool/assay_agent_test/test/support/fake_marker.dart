/// A marker of projects for the tests: it writes a mark file of its own
/// where assay would write its mark, and counts what it is asked.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';

/// A marker that writes, to the file it is given, a small JSON text that
/// names [label] and whether the results of the cross-file checks were
/// asked for; or that fails, where [failure] is given.
final class FakeMarker implements ProjectMarker {
  /// Creates the marker whose marks name [label], and that throws
  /// [failure] instead where it is given.
  FakeMarker({this.label = 'a mark', this.failure});

  /// What each mark this marker writes names.
  final String label;

  /// What the marker throws, once it has written a part of the file, or
  /// `null` for a marker that writes its mark.
  final MarkFailure? failure;

  /// The calls this marker was asked: the file and whether the cross-file
  /// results were asked for, in their order.
  final calls = <({String out, bool crossFile})>[];

  @override
  Future<void> mark({
    required String projectRoot,
    required String out,
    required bool crossFile,
  }) async {
    calls.add((out: out, crossFile: crossFile));
    final file = File(out);
    if (failure case final failure?) {
      file.writeAsStringSync('{"part');
      throw failure;
    }
    file.writeAsStringSync(
      jsonEncode({'label': label, 'crossFile': crossFile}),
    );
  }

  /// What the mark file at [path] holds, as this marker wrote it.
  static Map<String, Object?> read(String path) =>
      switch (jsonDecode(File(path).readAsStringSync())) {
        final Map<String, Object?> mark => mark,
        final other => throw FormatException('Not a mark: $other'),
      };
}
