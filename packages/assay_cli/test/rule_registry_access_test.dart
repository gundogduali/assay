import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  test('assay_cli takes its rules from the rule registry of assay', () {
    final rule = ruleRegistry.find('avoid_non_null_assertion');

    expect(rule?.name, 'avoid_non_null_assertion');
    expect(rule?.tier, Tier.blocking);
  });
}
