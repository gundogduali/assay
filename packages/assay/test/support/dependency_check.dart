/// The check that keeps `assay` free of command-line-only dependencies.
library;

/// The analyzer packages `assay` is built on.
const analyzerPackages = {'analyzer', 'analysis_server_plugin'};

/// The members of [dependencies] that `assay` may not depend on.
///
/// Allowed are the analyzer packages, and every package that `analyzer`
/// itself already brings in, directly or through its own dependencies,
/// according to [graph]: each package with the packages it depends on.
///
/// What only the plugin packages bring in is not allowed: a command-line
/// argument parser is among it.
List<String> disallowedDependencies(
  Iterable<String> dependencies,
  Map<String, List<String>> graph,
) {
  final allowed = <String>{...analyzerPackages};
  final pending = [...?graph['analyzer']];
  while (pending.isNotEmpty) {
    final package = pending.removeLast();
    if (allowed.add(package)) pending.addAll(graph[package] ?? const []);
  }
  return [
    for (final dependency in dependencies)
      if (!allowed.contains(dependency)) dependency,
  ];
}
