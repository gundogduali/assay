/// The hook leg of the end-to-end matrix on the application of `assay_cli`
/// that uses Flutter and is not published: a session of Claude Code played
/// through the three hooks of the agent plugin, in no repository and in a
/// throwaway repository, with the application's standing violations in the
/// baseline. The rest of the matrix, which is not about the hooks, stays
/// with the program. See `../support/hook_sessions.dart` for how the
/// sessions are played.
@Tags(['slow', 'end_to_end'])
library;

import 'package:test/test.dart';

import '../support/fixture_copy.dart';
import '../support/hook_sessions.dart';
import '../support/plugin_runs.dart';
import '../support/turn_end_answers.dart';

/// The keys of the three asset checks, whose results never enter the gate.
const _assetChecks = [
  'unused_assets',
  'oversized_assets',
  'missing_asset_variants',
];

void main() {
  final runs = PluginRuns();

  for (final inRepository in [false, true]) {
    test('a session of Claude Code played through the three hooks of the '
        'agent plugin, '
        '${inRepository ? 'in a throwaway repository' : 'in no repository'}, '
        'in the application with its standing violations in the baseline: '
        'a change that removes the last call of a function of a file it '
        'does not touch is handed over, once, with the cross-file result in '
        'that file, and the agent then stops without a word; the results of '
        'the asset checks are not in the message, for they never enter the '
        'gate', () async {
      final project = await runs.setUpProject(
        'matrix_application',
        (root) => copyFixture(cliFixture('matrix_application'), root),
        inRepository: inRepository,
      );
      final adopting = await project.assay(['baseline', 'update', '--add']);
      project.checkIn();
      final session = project.session('orphaning');

      await session.start();
      await session.edit(
        'lib/main.dart',
        replace: "      Text(farewell('world')),\n",
        by: '',
      );
      final handed = await session.turnEnd();
      final again = await session.turnEnd();

      expect(adopting.exitCode, 0, reason: adopting.err);
      expect(
        handed,
        handsOver(
          allOf(
            startsWith(
              gateHead(
                'PASS',
                '0 blocking, 0 advisory, 1 whole-project result, 1 changed file',
              ),
            ),
            contains('lib/greetings.dart'),
            contains('unused_code'),
            contains('`farewell`'),
            isNot(contains('oldGreeting')),
            isNot(anyOf([for (final check in _assetChecks) contains(check)])),
            isNot(contains('assets/images')),
          ),
        ),
      );
      expect(again, letsTheAgentStopWithoutAWord);
    }, testOn: posixShell);
  }
}
