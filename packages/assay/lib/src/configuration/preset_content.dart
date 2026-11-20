/// The keys of a `plugins.assay` entry that say where the plugin comes from
/// in a preset and in its development variant: a preset pins a version, and
/// its development variant loads the plugin by path.
const _pluginSourceKeys = {'version', 'path'};

/// The content of a preset file without the source of the plugin: what a
/// preset and its development variant have in common.
///
/// [options] is the content of an options file as plain maps, lists and
/// scalars. The result is a copy of it in which the `plugins.assay` entry,
/// where it is a map, has neither a `version` nor a `path`.
///
/// It is the one notion of "identical apart from the plugin's source": the
/// configuration reader takes a file as the development variant of a preset
/// exactly when [sameContent] holds for the two results, and the test that
/// keeps each pair identical compares the same two results.
Object? withoutPluginSource(Object? options) {
  if (options is! Map<Object?, Object?>) return options;
  final plugins = options['plugins'];
  if (plugins is! Map<Object?, Object?>) return options;
  final entry = plugins['assay'];
  if (entry is! Map<Object?, Object?>) return options;
  return {
    ...options,
    'plugins': {
      ...plugins,
      'assay': {
        for (final MapEntry(:key, :value) in entry.entries)
          if (!_pluginSourceKeys.contains(key)) key: value,
      },
    },
  };
}

/// Whether [a] and [b], each plain maps, lists and scalars, hold the same
/// content: maps with the same keys and the same content at each, in any
/// order; lists with the same content in the same order; equal scalars.
bool sameContent(Object? a, Object? b) {
  if (a is Map<Object?, Object?> && b is Map<Object?, Object?>) {
    return a.length == b.length &&
        a.keys.every(
          (key) => b.containsKey(key) && sameContent(a[key], b[key]),
        );
  }
  if (a is List<Object?> && b is List<Object?>) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (!sameContent(a[index], b[index])) return false;
    }
    return true;
  }
  return a == b;
}
