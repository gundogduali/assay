import 'package:fair_share/bill_split.dart';
import 'package:fair_share/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads amounts with a dot, a comma or no decimals', () {
    expect(parseCents('84'), 8400);
    expect(parseCents('84.5'), 8450);
    expect(parseCents(' 84,50 '), 8450);
    expect(parseCents('0.07'), 7);
  });

  test('reads nothing that is not an amount', () {
    expect(parseCents(''), isNull);
    expect(parseCents('84.505'), isNull);
    expect(parseCents('-3'), isNull);
    expect(parseCents('a lot'), isNull);
  });

  test('writes cents with two decimals', () {
    expect(formatCents(8450), '84.50');
    expect(formatCents(7), '0.07');
    expect(formatCents(-120), '-1.20');
  });

  test('rounds each share up and reports what is left over', () {
    final split = BillSplit.of(billCents: 10000, tipPercent: 10, people: 3);

    expect(split.tipCents, 1000);
    expect(split.totalCents, 11000);
    expect(split.perPersonCents, 3667);
    expect(split.leftOverCents, 1);
  });
}
