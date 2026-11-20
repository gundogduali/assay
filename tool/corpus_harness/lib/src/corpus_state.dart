import 'dart:convert';

import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:corpus_harness/src/corpus.dart';
import 'package:crypto/crypto.dart';

/// The identifier of the state of the corpus at the directory [root]: one
/// hexadecimal digest, 64 characters long, of everything a measurement
/// depends on in the corpus.
///
/// It covers the list of defect classes, the corpus tasks and the corpus
/// samples, each file with its path and its content. The measurement tables
/// are no part of it, and neither is what a tool leaves behind: a directory
/// named `build`, and any file or directory whose name starts with a dot.
///
/// Two corpora with the same files have the same identifier, whatever
/// machine they are on and whether or not version control knows them.
String corpusStateOf(String root, {ResourceProvider? resourceProvider}) {
  final provider = resourceProvider ?? PhysicalResourceProvider.INSTANCE;
  final context = provider.pathContext;
  final entries = <String>[];

  void addFile(File file, String path) {
    final content = sha256.convert(file.readAsBytesSync());
    entries.add('$path\x00$content');
  }

  void addFolder(Folder folder, String path) {
    final children = folder.getChildren()
      ..sort((a, b) => a.shortName.compareTo(b.shortName));
    for (final child in children) {
      final name = child.shortName;
      if (name.startsWith('.')) continue;
      if (child is File) {
        addFile(child, '$path/$name');
      } else if (child is Folder && name != 'build') {
        addFolder(child, '$path/$name');
      }
    }
  }

  final defectClasses = provider.getFile(
    context.join(root, CorpusLayout.defectClasses),
  );
  if (defectClasses.exists) addFile(defectClasses, CorpusLayout.defectClasses);
  for (final part in const [CorpusLayout.samples, CorpusLayout.tasks]) {
    final folder = provider.getFolder(context.join(root, part));
    if (folder.exists) addFolder(folder, part);
  }
  return '${sha256.convert(utf8.encode(entries.join('\n')))}';
}
