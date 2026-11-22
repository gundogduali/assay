import 'package:analyzer/file_system/file_system.dart';

/// The Dart files in and below [root], the root directory of a project, in
/// no order: every one except in a directory of which [holdsNoSource] says
/// that it holds no file of the project, by its name and whether it is
/// directly under [root].
///
/// A directory that cannot be read holds nothing, and a link back to a
/// directory that led to it is not followed.
List<String> dartFilesBelow(
  Folder root,
  bool Function(String name, {required bool underRoot}) holdsNoSource,
) {
  final files = <String>[];
  final context = root.provider.pathContext;

  // [entered] holds the directories that led to [folder], each by the path
  // behind every link.
  void addFilesIn(Folder folder, Set<String> entered) {
    final String target;
    final List<Resource> children;
    try {
      target = folder.resolveSymbolicLinksSync().path;
      if (!entered.add(target)) return;
      children = folder.getChildren();
    } on FileSystemException {
      // A directory that cannot be read holds nothing to judge.
      return;
    }
    final isRoot = folder.path == root.path;
    for (final child in children) {
      if (child is Folder) {
        if (holdsNoSource(child.shortName, underRoot: isRoot)) continue;
        addFilesIn(child, entered);
      } else if (context.extension(child.path) == '.dart') {
        files.add(child.path);
      }
    }
    entered.remove(target);
  }

  addFilesIn(root, {});
  return files;
}
