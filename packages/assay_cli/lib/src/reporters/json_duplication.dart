import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';

/// [duplication] as the result schema holds duplicated code
/// (`$defs/duplication`): the thresholds it was found by, each file with
/// its code lines, its duplicated lines and the number of its regions, the
/// total with its share, and the number of blocks with a copy in a file of
/// it.
///
/// With [newLines], the new code lines of each changed file and how many
/// of them are duplicated, by the file's path, as the gate on a change
/// counts them: each of those files holds its new counts as well, and the
/// sum of them stands after the total.
///
/// A count is a number of lines; the share in percent, rounded up to one
/// decimal, is for showing, and `null` where there is no code line.
Map<String, Object?> duplicationJson(
  ReportedDuplication duplication, {
  Map<String, DuplicationCount>? newLines,
}) => {
  'minTokens': duplication.settings.minTokens,
  'minLines': duplication.settings.minLines,
  'files': [
    for (final MapEntry(key: path, value: file) in duplication.files.entries)
      {
        'path': path,
        'codeLines': file.codeLines,
        'duplicatedLines': file.duplicatedLines.length,
        'regions': file.regions.length,
        if (newLines?[path] case final count?) ...{
          'newCodeLines': count.codeLines,
          'newDuplicatedLines': count.duplicatedLines,
        },
      },
  ],
  'total': _count(duplication.total),
  if (newLines != null)
    'newLines': _count(DuplicationCount.sum(newLines.values)),
  'blocks': duplication.blocks,
};

Map<String, Object?> _count(DuplicationCount count) => {
  'codeLines': count.codeLines,
  'duplicatedLines': count.duplicatedLines,
  'percent': count.percent,
};
