/// The release checks of the repository at a root, each with its outcome:
/// what `dart tool/release_checks.dart` runs and prints.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'history.dart';
import 'outcome.dart';
import 'package_checks.dart';
import 'plugin_checks.dart';
import 'provenance.dart';
import 'published_files.dart';
import 'repository.dart';
import 'trace_checks.dart';

/// The packages of the repository that are built on assay's plugin and
/// that no project adopts, so that depending on `assay` is what they are:
/// each by its path, with why it may.
const pluginFixtures = {
  'packages/assay/test/fixtures/advisory_plugin':
      "a fixture plugin: assay's plugin with a rule registry of its own",
};

/// What the release checks read of the repository at [root], read once.
final class Repository {
  Repository(this.root) : files = repositoryFiles(root);

  final String root;

  /// The files of the repository, by their paths with forward slashes.
  final List<String> files;

  /// The files each published package would publish, by package name.
  late final Map<String, List<String>> published = {
    for (final package in publishedPackages)
      package: publishedFiles(p.join(root, 'packages', package)),
  };

  late final Map<String, String?> _texts = {
    for (final file in files) file: textOf(root, file),
  };

  /// The text of each file of the repository that is text, by its path.
  Iterable<({String file, String text})> get texts => [
    for (final MapEntry(key: file, value: text) in _texts.entries)
      if (text != null) (file: file, text: text),
  ];

  /// The text of [file], or null where it is not text.
  String? textAt(String file) => _texts[file];

  /// The content of [file]: its text, or where it is not text its bytes,
  /// each read as one character.
  Content contentAt(String file) => switch (_texts[file]) {
    final text? => (text: text, isText: true),
    null => (text: bytesOf(root, file), isText: false),
  };

  Map<Object?, Object?> pubspec(String package) =>
      pubspecOf(root, 'packages/$package');

  /// The files of the agent plugin that its digest covers, by their paths
  /// relative to [pluginDirectory], each with its content: every file of
  /// the plugin but [versionDigestFile], a text with its line breaks as
  /// line feeds, so that a checkout that writes them otherwise has the
  /// same digest; a launcher of [launcherFiles] as it is, as its line
  /// endings decide whether it runs.
  Map<String, List<int>> get pluginFiles => {
    for (final file in files)
      if (file.startsWith('$pluginDirectory/') &&
          file != '$pluginDirectory/$versionDigestFile')
        file.substring(pluginDirectory.length + 1): switch (textAt(file)) {
          final text?
              when !launcherFiles.contains(
                file.substring(pluginDirectory.length + 1),
              ) =>
            utf8.encode(text.replaceAll('\r\n', '\n')),
          _ => File(fileAt(root, file)).readAsBytesSync(),
        },
  };

  /// The shell scripts of the repository and the launchers of the agent
  /// plugin, by their paths, each with its bytes.
  Map<String, List<int>> get scripts => {
    for (final file in files)
      if (launcherFiles.any(
            (launcher) => file == '$pluginDirectory/$launcher',
          ) ||
          isShellScript(file, (textAt(file) ?? '').split('\n').first))
        file: File(fileAt(root, file)).readAsBytesSync(),
  };

  /// The JSON content of [file], or null where it is missing or no JSON.
  Object? jsonAt(String file) => jsonOrNull(textAt(file));
}

/// The preset files each name the plugin at exactly the version of
/// `assay_lints`.
Outcome versionPins(Repository repository) => Outcome.of(
  'version pins',
  versionPinProblems(
    version: repository.pubspec('assay_lints')['version'],
    presets: {
      for (final name in presetNames)
        name: yamlOf(repository.root, 'packages/assay_lints/lib/$name.yaml'),
    },
  ),
  note:
      'the three presets name the plugin at '
      '${repository.pubspec('assay_lints')['version']}',
);

/// The three packages carry one version, which the program depends on.
Outcome oneVersion(Repository repository) => Outcome.of(
  'one version number',
  oneVersionProblems({
    for (final package in publishedPackages)
      package: repository.pubspec(package),
  }),
  note:
      'assay, assay_cli and assay_lints at '
      '${repository.pubspec('assay')['version']}; assay_cli installs '
      '`$commandName`',
);

/// `assay_lints` has no dependency and publishes its presets alone.
Outcome lintsPackage(Repository repository) => Outcome.of(
  'assay_lints has no dependency',
  lintsPackageProblems(
    pubspec: repository.pubspec('assay_lints'),
    files: repository.published['assay_lints'] ?? const [],
  ),
  note:
      'no dependency of any kind, SDK $lintsSdkConstraint, and it would '
      'publish ${repository.published['assay_lints']?.join(', ') ?? 'nothing'}',
);

/// Every package carries a readme, a changelog whose first entry is its
/// version, and a licence.
Outcome carriedFiles(Repository repository) =>
    Outcome.of('readme, changelog and licence', [
      for (final package in publishedPackages)
        ...carriedFilesProblems(
          package,
          version: repository.pubspec(package)['version'],
          files: repository.published[package] ?? const [],
          texts: (
            readme: repository.textAt('packages/$package/README.md'),
            changelog: repository.textAt('packages/$package/CHANGELOG.md'),
          ),
        ),
    ]);

/// The pubspecs of the projects and examples of the repository: every
/// pubspec but those of the workspace, its members and [pluginFixtures].
Iterable<(String, Object?)> _projectPubspecs(Repository repository) {
  final members = {'.', ...workspaceMembers(repository.root)};
  return [
    for (final file in repository.files)
      if (p.posix.basename(file) == 'pubspec.yaml' &&
          !members.contains(p.posix.dirname(file)) &&
          !pluginFixtures.containsKey(p.posix.dirname(file)))
        (file, yamlOf(repository.root, file)),
    for (final (:file, :text) in repository.texts)
      if (file.endsWith('.md'))
        for (final example in examplePubspecsIn(text)) (file, example),
  ];
}

/// No trace of the program run from a dependency of the project.
Outcome oldInstallRoute(Repository repository) => _traces(
  repository,
  'no trace of the old install route',
  oldInstallRoutePattern,
  package: 'assay_cli',
);

/// No trace of the presets in the package of the plugin.
Outcome oldLayout(Repository repository) => _traces(
  repository,
  'no trace of the old layout',
  oldPresetAddressPattern,
  package: 'assay',
);

Outcome _traces(
  Repository repository,
  String name,
  RegExp pattern, {
  required String package,
}) {
  final projects = _projectPubspecs(repository).toList();
  return Outcome.of(
    name,
    [
      for (final (:file, :text) in repository.texts)
        for (final place in placesOf(pattern, file, text))
          '${place.file}:${place.line}:${place.column}',
      for (final (file, pubspec) in projects)
        ...projectDependencyProblems(file, pubspec, package),
    ],
    note:
        '${repository.files.length} files and ${projects.length} '
        'projects and examples read',
  );
}

/// No development variant is among the files a package would publish.
Outcome variantsUnpublished(Repository repository) =>
    Outcome.of('no development variant is published', [
      for (final MapEntry(key: package, value: files)
          in repository.published.entries)
        ...variantProblems(
          package,
          files,
          (file) => isYamlFile(file)
              ? yamlOf(repository.root, 'packages/$package/$file')
              : null,
        ),
    ]);

/// Nothing a package keeps for its development is among what it would
/// publish.
Outcome nothingLeaks(Repository repository) => Outcome.of(
  'nothing unpublished leaks',
  [
    for (final MapEntry(key: package, value: files)
        in repository.published.entries)
      ...leakProblems(package, files),
  ],
  note: [
    for (final MapEntry(key: package, value: files)
        in repository.published.entries)
      '$package ${files.length} files',
  ].join(', '),
);

/// The three packages are guarded alike from being published by mistake:
/// all three or none carry `publish_to: none`.
Outcome publishGuard(Repository repository) {
  final guarded = [
    for (final package in publishedPackages)
      if (repository.pubspec(package)['publish_to'] == 'none') package,
  ];
  return Outcome.of(
    'publish guard',
    [
      if (guarded.isNotEmpty && guarded.length < publishedPackages.length)
        'Only ${guarded.join(', ')} of the three carry `publish_to: none`.',
    ],
    note: guarded.isEmpty
        ? 'none of the three carries publish_to: none'
        : 'all three still carry publish_to: none, which the person who '
              'publishes removes from the three at once',
  );
}

/// The manifest, the hooks file and the marketplace file of the agent
/// plugin for Claude Code agree.
Outcome pluginManifests(Repository repository) => Outcome.of(
  'the agent plugin and its marketplace agree',
  pluginManifestProblems(
    manifest: repository.jsonAt('$pluginDirectory/$manifestFile'),
    hooks: repository.jsonAt('$pluginDirectory/$hooksFile'),
    marketplace: repository.jsonAt(marketplaceFile),
  ),
  note:
      '$pluginName in the marketplace $marketplaceName, with the hooks '
      '${hookEvents.keys.join(', ')}',
);

/// The package of the plugin's program needs nothing but the SDK, is never
/// published, and carries the plugin's version.
Outcome pluginPackage(Repository repository) => Outcome.of(
  'the agent plugin has no dependency',
  pluginPackageProblems(
    pubspec: pubspecOf(repository.root, '$pluginDirectory/$programPackage'),
    entry: repository.textAt('$pluginDirectory/$programEntry'),
    version: pluginManifestVersion(repository),
    workspaceMembers: workspaceMembers(repository.root),
  ),
  note: 'no dependency of any kind, publish_to: none, in no workspace',
);

/// The version of the plugin changed with its files.
Outcome pluginVersion(Repository repository) {
  final version = pluginManifestVersion(repository);
  final digest = pluginDigest(repository.pluginFiles);
  return Outcome.of(
    'the agent plugin version changed with its files',
    pluginVersionProblems(
      version: version,
      digest: digest,
      recorded: repository.textAt('$pluginDirectory/$versionDigestFile'),
    ),
    note: '$version, digest $digest',
  );
}

/// The version of the plugin, as Claude Code's manifest names it; null
/// where it names none.
Object? pluginManifestVersion(Repository repository) =>
    switch (repository.jsonAt('$pluginDirectory/$manifestFile')) {
      {'version': final Object? version} => version,
      _ => null,
    };

/// The shell scripts of the repository and the launchers of the agent
/// plugin keep line feeds, which a shell needs, in every checkout.
Outcome scriptLineEndings(Repository repository) {
  final scripts = repository.scripts;
  return Outcome.of(
    'shell scripts and launchers keep line feeds',
    scriptProblems(
      scripts,
      lineEndings: lineEndingsOf(repository.root, scripts.keys),
    ),
    note: scripts.keys.join(', '),
  );
}

/// What `claude plugin validate` says of the marketplace and of the plugin,
/// where Claude Code's program is on the PATH; skipped where it is not, as
/// in CI, which does not need it.
Future<Outcome> claudeValidation(Repository repository) async {
  const name = 'claude plugin validate';
  final failures = <String>[];
  for (final target in ['.', pluginDirectory]) {
    final ProcessResult run;
    try {
      run = await Process.run('claude', [
        'plugin',
        'validate',
        target,
      ], workingDirectory: repository.root);
    } on ProcessException {
      return const Outcome(name, Verdict.skipped, ['claude is not on PATH']);
    }
    if (run.exitCode != 0) {
      failures.add(
        '$target, exit code ${run.exitCode}: ${'${run.stdout}'.trim()}',
      );
    }
  }
  return Outcome.of(name, failures, note: 'the marketplace and the plugin');
}

/// Nothing in the repository names the package assay was written without:
/// the names are [terms], the text of [provenanceVariable].
Outcome provenance(Repository repository, String? terms) {
  const name = 'provenance';
  final patterns = provenanceTermsOf(terms).map(patternOfTerm).toList();
  if (patterns.isEmpty) return _unsupplied(name);
  return Outcome.of(
    name,
    [
      for (final file in repository.files)
        for (final naming in namingsIn(
          file,
          repository.contentAt(file),
          patterns,
        ))
          describeNaming(naming),
    ],
    note:
        '${patterns.length} names looked for in ${repository.files.length} '
        'files and their paths',
  );
}

/// Nothing in the history of the repository names the package assay was
/// written without: no commit message, no ref and no path any commit
/// holds. The names are [terms], as for [provenance].
Outcome provenanceInHistory(Repository repository, String? terms) {
  const name = 'provenance in the history';
  final patterns = provenanceTermsOf(terms).map(patternOfTerm).toList();
  if (patterns.isEmpty) return _unsupplied(name);
  final history = historyOf(repository.root);
  return Outcome.of(
    name,
    historyNamings(history, patterns, current: repository.files.toSet()),
    note:
        '${patterns.length} names looked for in ${history.messages.length} '
        'messages, ${history.refs.length} refs and ${history.paths.length} '
        'paths',
  );
}

Outcome _unsupplied(String name) => Outcome(name, Verdict.failed, [
  'The names to look for are not supplied, and the repository does not '
      'hold them. Set $provenanceVariable to them, one per line or '
      'separated by commas, or pass --skip-provenance.',
]);
