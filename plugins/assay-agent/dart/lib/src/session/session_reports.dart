import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// The names of the full reports of the gate in a session, under
/// `.dart_tool/assay_agent/reports/` of the project.
///
/// The message to the agent is cut to its budget; the full report is the
/// result with nothing cut, which assay writes where the agent plugin asks
/// it to, and the message names its path. There is one report file for
/// each session and scope: a gate run replaces the report of the run
/// before.
abstract final class SessionReports {
  /// The directory of the reports, relative to the project root, with
  /// forward slashes.
  static const directory = '$stateDirectory/reports';

  /// The scopes the gate judges, by the names assay gives them.
  static const scopes = {'changed', 'project', 'paths'};

  /// What the name of a report file begins with.
  static const _prefix = 'gate-';

  /// What the name of a report file ends with.
  static const _extension = '.txt';

  /// The path of the full report of a gate run of [scope], one of
  /// [scopes], in [session], relative to the project root, with forward
  /// slashes.
  ///
  /// Throws an [ArgumentError] when [scope] is none of [scopes].
  static String pathOf({required String scope, required String session}) {
    if (!scopes.contains(scope)) {
      throw ArgumentError.value(scope, 'scope', 'Not a scope of the gate');
    }
    final name = SessionStore.fileNameOf(session);
    return '$directory/$_prefix$scope-$name$_extension';
  }

  /// The name that stands for a session in [file], the name of a file in
  /// [directory]: the session whose report of some scope the file is, as
  /// [SessionStore.fileNameOf] names it. `null` where [file] is no report
  /// of a session, as [pathOf] names one.
  static String? sessionNameIn(String file) {
    if (!file.startsWith(_prefix) || !file.endsWith(_extension)) return null;
    final named = file.substring(
      _prefix.length,
      file.length - _extension.length,
    );
    for (final scope in scopes) {
      if (!named.startsWith('$scope-')) continue;
      final session = named.substring(scope.length + 1);
      return SessionStore.isFileName(session) ? session : null;
    }
    return null;
  }
}
