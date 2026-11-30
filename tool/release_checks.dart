/// The release checks: the last gate before a version of assay is handed
/// to its users, one line for each check.
///
///     dart tool/release_checks.dart
///
/// It checks what the three published packages are and what they would
/// publish, without publishing anything and without asking the package
/// repository: one version number, which `assay_cli` depends on exactly and
/// every preset pins the plugin to; `assay_lints` without a dependency;
/// a readme, a changelog and an example for each; no trace of the old install route or
/// of the old layout; no development variant and nothing else that is kept
/// for development among the published files (pub's own rules for which
/// files a package publishes, see `tool/release/published_files.dart`);
/// the agent plugin, whose manifest, hooks and marketplace agree, for
/// Claude Code and for Codex, at one version, whose program needs nothing
/// but the SDK, whose version changed with its files, and which holds no
/// symbolic link (`tool/release/plugin_checks.dart`,
/// `tool/release/codex_plugin_checks.dart`); shell scripts and the
/// plugin's launchers that keep line feeds in every checkout; and where
/// Claude Code's program is on the PATH what `claude plugin validate` says
/// of it;
/// and the provenance of the repository. Then it runs the earlier checks of
/// the repository again, together: the tests that hold them, and the
/// validation of the corpus.
///
/// Two earlier checks start an analysis server: assay's own source judged
/// with its own `strict` preset, and the names of the SDK's own lints and
/// diagnostics. They are left to the leg (`tool/leg.dart`), which runs them
/// in steps of their own and this script in another; with
/// `--with-analysis-server` this script runs them too.
///
/// The provenance check needs the names it looks for, which the repository
/// never holds: it reads them from the environment variable
/// `ASSAY_PROVENANCE_TERMS`, and fails when it is not set, unless
/// `--skip-provenance` is given. In CI the variable comes from the secret
/// of the same name, and a step of its own runs the check with
/// `--provenance-only`, where the secret is set.
///
/// With `--history` the provenance check also reads the history of the
/// repository: every commit message, every ref and every path any commit
/// holds, which takes longer and needs the whole history; CI's step of the
/// provenance check fetches all of it and passes this.
///
/// With `--list-published` it also prints each file each package would
/// publish. It exits with 0 only when no check failed.
library;

import 'dart:io';

import 'release/codex_release_checks.dart';
import 'release/earlier_checks.dart';
import 'release/outcome.dart';
import 'release/provenance.dart';
import 'release/release_checks.dart';

const _skipProvenance = '--skip-provenance';
const _provenanceOnly = '--provenance-only';
const _withAnalysisServer = '--with-analysis-server';
const _listPublished = '--list-published';
const _history = '--history';
const Set<String> _options = {
  _skipProvenance,
  _provenanceOnly,
  _withAnalysisServer,
  _listPublished,
  _history,
};

/// The exit code of a call with an argument the script does not know.
const _wrongUsage = 64;

Future<void> main(List<String> arguments) async {
  if (!_isUsage(arguments)) {
    stderr.writeln(
      'Not a call of the release checks: ${arguments.join(' ')}\n'
      'Usage: dart tool/release_checks.dart [${_options.join('] [')}]\n'
      '$_skipProvenance excludes $_provenanceOnly and $_history.',
    );
    exitCode = _wrongUsage;
    return;
  }

  final root = File.fromUri(Platform.script).parent.parent.path;
  final repository = Repository(root);
  final terms = Platform.environment[provenanceVariable];
  final outcomes = [
    ...arguments.contains(_provenanceOnly)
        ? [provenance(repository, terms)]
        : await _allChecks(
            repository,
            terms: arguments.contains(_skipProvenance) ? null : terms,
            skipsProvenance: arguments.contains(_skipProvenance),
            withAnalysisServer: arguments.contains(_withAnalysisServer),
          ),
    if (arguments.contains(_history)) provenanceInHistory(repository, terms),
  ];

  if (arguments.contains(_listPublished)) _printPublished(repository);
  stdout.writeln('=== The release checks');
  for (final outcome in outcomes) {
    stdout.writeln(outcome.text);
  }
  final passed = outcomes.every((outcome) => outcome.verdict != Verdict.failed);
  stdout.writeln(
    passed ? 'The release checks passed.' : 'The release checks FAILED.',
  );
  exitCode = passed ? 0 : 1;
}

/// Whether [arguments] are a call of the release checks: known options
/// only, and no skipping of the provenance check together with a call for it.
bool _isUsage(List<String> arguments) {
  if (arguments.any((argument) => !_options.contains(argument))) return false;
  final skips = arguments.contains(_skipProvenance);
  final asksForIt =
      arguments.contains(_provenanceOnly) || arguments.contains(_history);
  return !(skips && asksForIt);
}

Future<List<Outcome>> _allChecks(
  Repository repository, {
  required String? terms,
  required bool skipsProvenance,
  required bool withAnalysisServer,
}) async => [
  versionPins(repository),
  oneVersion(repository),
  lintsPackage(repository),
  carriedFiles(repository),
  oldInstallRoute(repository),
  oldLayout(repository),
  variantsUnpublished(repository),
  nothingLeaks(repository),
  publishGuard(repository),
  pluginManifests(repository),
  codexPluginManifests(repository),
  pluginPackage(repository),
  pluginVersion(repository),
  pluginLinks(repository),
  scriptLineEndings(repository),
  await claudeValidation(repository),
  if (skipsProvenance)
    const Outcome('provenance', Verdict.skipped, ['$_skipProvenance given'])
  else
    provenance(repository, terms),
  ...await earlierChecks(
    repository.root,
    withAnalysisServer: withAnalysisServer,
  ),
];

void _printPublished(Repository repository) {
  for (final MapEntry(key: package, value: files)
      in repository.published.entries) {
    stdout.writeln('=== What $package would publish, ${files.length} files');
    files.forEach(stdout.writeln);
  }
}
