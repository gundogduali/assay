/// What the repository check and the leg share: which packages of the
/// workspace hold Dart source, and what in the result of a gate run fails
/// the check of assay's own source.
library;

import 'dart:convert';

/// The packages of the workspace that hold Dart source, each by its path
/// from the root of the workspace, with forward slashes.
///
/// `tool/judge_own_source.dart` judges each in a run of its own,
/// `tool/leg.dart` runs the tests of each, and each has an options file of
/// one line that includes the one at the root of the workspace. A test of
/// `packages/assay` holds the list against the members of the workspace, so
/// that a package which is added with source cannot stay unjudged.
/// `packages/assay_lints` is not among them: it holds the preset files and
/// no Dart source.
const packagesWithSource = [
  'packages/assay',
  'packages/assay_cli',
  'tool/assay_agent_test',
  'tool/corpus_harness',
];

/// What the result of a gate run on the whole project of one package, the
/// JSON text [result], holds that fails the check although the gate may
/// have passed. A run that judged no file is among it: it says nothing
/// about the source.
List<String> failuresCountedIn(String result) {
  if (jsonDecode(result) case {
    'config': {
      'preset': final Object? preset,
      'rulesOff': final List<Object?> off,
    },
    'summary': {
      'blocking': final int blocking,
      'advisory': final int advisory,
      'inBaseline': final int inBaseline,
      'filesJudged': final int filesJudged,
    },
  }) {
    return [
      if (preset != 'strict') 'the preset is $preset, and not strict',
      if (off.isNotEmpty) 'the options switch off ${off.join(', ')}',
      if (filesJudged == 0) 'no file was judged',
      if (blocking > 0) '$blocking blocking violations',
      if (advisory > 0) '$advisory advisory violations',
      if (inBaseline > 0) '$inBaseline violations the baseline knows',
    ];
  }
  return const ['the result of the gate is not in the form the check reads'];
}
