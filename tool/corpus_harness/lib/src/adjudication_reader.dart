import 'package:corpus_harness/src/corpus.dart';
import 'package:corpus_harness/src/corpus_files.dart';
import 'package:corpus_harness/src/record_fields.dart';
import 'package:yaml/yaml.dart';

final _publishedFingerprint = RegExp(r'^[0-9a-f]{64}$');

/// The adjudications of the sample in [directory] of the corpus in
/// [files], or `null` with a problem when its adjudication file cannot be
/// read or has no list. An adjudication with a problem is left out.
List<Adjudication>? readAdjudications(CorpusFiles files, String directory) {
  final path = '$directory/${CorpusLayout.adjudications}';
  final map = files.readMap(path);
  if (map == null) return null;
  final fields = RecordFields(map, path, 'an adjudication file', files.problem);
  final entries = fields.list('adjudications');
  fields.finish();
  if (entries == null) return null;

  final adjudications = <Adjudication>[];
  final seen = <String>{};
  for (final (index, node) in entries.nodes.indexed) {
    final where = 'Adjudication ${index + 1}';
    final adjudication = _readAdjudication(files, path, node, where);
    if (adjudication == null) continue;
    if (!seen.add(adjudication.fingerprint)) {
      files.problem(
        path,
        '$where is written twice: an adjudication before it '
        'has the same fingerprint.',
      );
      continue;
    }
    adjudications.add(adjudication);
  }
  return adjudications;
}

/// The adjudication that [node] holds in the adjudication file at [path],
/// or `null` with a problem when it is none or lacks a field. [where] says
/// which adjudication of the file it is.
Adjudication? _readAdjudication(
  CorpusFiles files,
  String path,
  YamlNode node,
  String where,
) {
  if (node is! YamlMap) {
    files.problem(path, '$where is not a map of fields.');
    return null;
  }
  final entry =
      RecordFields(node, path, 'an adjudication', files.problem, where: where)
        // Kept for the reader; the fingerprint is what finds the report.
        ..allow('file')
        ..allow('line')
        ..allow('text');
  final fingerprint = entry.text('fingerprint', form: _publishedFingerprint);
  final rule = entry.text('rule');
  final verdict = entry.oneOf('verdict', {
    for (final verdict in AdjudicationVerdict.values) verdict.key: verdict,
  });
  final note = entry.text('note');
  final adjudicatedBy = entry.text('adjudicated_by');
  final adjudicatedOn = entry.date('adjudicated_on');
  entry.finish();
  return switch ((fingerprint, rule, verdict, note, adjudicatedBy)) {
    (
      final fingerprint?,
      final rule?,
      final verdict?,
      final note?,
      final adjudicatedBy?,
    )
        when adjudicatedOn != null =>
      Adjudication(
        fingerprint: fingerprint,
        rule: rule,
        verdict: verdict,
        note: note,
        adjudicatedBy: adjudicatedBy,
        adjudicatedOn: adjudicatedOn,
      ),
    _ => null,
  };
}
