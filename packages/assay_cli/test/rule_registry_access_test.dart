import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  test('assay_cli takes its rules from the rule registry of assay', () {
    final rule = ruleRegistry.find('avoid_non_null_assertion');

    expect(rule?.name, 'avoid_non_null_assertion');
    expect(rule?.tier, Tier.blocking);
  });

  test('the command-line program knows the 112 rules of the rule registry '
      'unless it is given others, and names each of them in what `config` '
      'prints', () async {
    final out = StringBuffer();

    await runAssay(
      ['config'],
      CommandEnvironment(
        workingDirectory: fixtureProject('clean_project'),
        out: out,
        err: StringBuffer(),
      ),
    );

    for (final rule in ruleRegistry.rules) {
      expect('$out', contains(rule.name));
    }
    expect(ruleRegistry.rules, hasLength(112));
  });
}
