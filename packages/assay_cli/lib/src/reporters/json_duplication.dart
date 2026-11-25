import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';

/// [duplication] as the result schema holds duplicated code
/// (`$defs/duplication`): the thresholds it was found by, each file with
/// its code lines, its duplicated lines and the number of its regions, the
/// total with its share, and the number of blocks with a copy in a file of
/// it.
///
/// A count is a number of lines; the share in percent, rounded up to one
/// decimal, is for showing, and `null` where there is no code line.
Map<String, Object?> duplicationJson(ReportedDuplication duplication) => {
  'minTokens': duplication.settings.minTokens,
  'minLines': duplication.settings.minLines,
  'files': [
    for (final MapEntry(key: path, value: file) in duplication.files.entries)
      {
        'path': path,
        'codeLines': file.codeLines,
        'duplicatedLines': file.duplicatedLines.length,
        'regions': file.regions.length,
      },
  ],
  'total': _count(duplication.total),
  'blocks': duplication.blocks,
};

Map<String, Object?> _count(DuplicationCount count) => {
  'codeLines': count.codeLines,
  'duplicatedLines': count.duplicatedLines,
  'percent': count.percent,
};
