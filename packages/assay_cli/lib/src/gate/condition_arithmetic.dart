/// The exact arithmetic of the gate conditions: whether a count of lines
/// is on the side of a threshold that passes, and how many lines it is
/// from it, computed in whole numbers, so that no rounding of a double
/// decides a condition.
library;

/// Whether [part] lines of [whole] are at least [percent] percent of them:
/// part×100 ≥ percent×whole, exactly.
bool reachesShare(int part, int whole, num percent) {
  final (:numerator, :denominator) = _exactly(percent);
  return BigInt.from(part) * _hundred * denominator >=
      numerator * BigInt.from(whole);
}

/// Whether [part] lines of [whole] are at most [percent] percent of them:
/// part×100 ≤ percent×whole, exactly.
bool staysWithinShare(int part, int whole, num percent) {
  final (:numerator, :denominator) = _exactly(percent);
  return BigInt.from(part) * _hundred * denominator <=
      numerator * BigInt.from(whole);
}

/// How many more than [part] of [whole] lines it takes to reach [percent]
/// percent of them: none where [part] reaches it.
int linesShortOfShare(int part, int whole, num percent) {
  final (:numerator, :denominator) = _exactly(percent);
  // The fewest lines that reach it, rounded up.
  final hundredths = denominator * _hundred;
  final needed =
      (numerator * BigInt.from(whole) + hundredths - BigInt.one) ~/ hundredths;
  final short = needed.toInt() - part;
  return short > 0 ? short : 0;
}

/// How many fewer than [part] of [whole] lines it takes to stay within
/// [percent] percent of them: none where [part] stays within it.
int linesOverShare(int part, int whole, num percent) {
  final (:numerator, :denominator) = _exactly(percent);
  // The most lines that stay within it, rounded down.
  final allowed = (numerator * BigInt.from(whole)) ~/ (denominator * _hundred);
  final over = part - allowed.toInt();
  return over > 0 ? over : 0;
}

/// How many decimals a share compared with [percent] is shown with: as
/// many as the decimal form of [percent] writes, and at least one. A share
/// shown so, rounded away from the side that passes ([shownShare]), is
/// never shown on the other side of [percent] than the one it is on.
int shownDecimalsOf(num percent) {
  final scale = _decimalFormOf(percent).scale;
  return scale > 1 ? scale : 1;
}

/// The share that [part] lines of [whole] are, in percent, rounded to
/// [decimals] decimals: up where [up] says, else down. `null` where
/// [whole] is 0, as there is no share of no line.
///
/// It is for showing: rounded to the decimals of a threshold
/// ([shownDecimalsOf]), down for a floor and up for a ceiling, it never
/// shows a condition that failed met, nor one that passed failed. 501 of
/// 10,000 lines show as 5.01% beside a ceiling of 5.05%, where tenths
/// rounded up would show 5.1%.
double? shownShare(
  int part,
  int whole, {
  required int decimals,
  required bool up,
}) {
  if (whole == 0) return null;
  final scale = _ten.pow(decimals);
  final numerator = BigInt.from(part) * _hundred * scale;
  final denominator = BigInt.from(whole);
  final rounded = up
      ? (numerator + denominator - BigInt.one) ~/ denominator
      : numerator ~/ denominator;
  return rounded.toDouble() / scale.toDouble();
}

/// A whole in percent.
final _hundred = BigInt.from(_whole);

const _whole = 100;

/// [percent], a number from 0 to 100, as the fraction its decimal form
/// writes: 69.9 is 699/10, which no double holds.
({BigInt numerator, BigInt denominator}) _exactly(num percent) {
  final (:digits, :scale) = _decimalFormOf(percent);
  return scale >= 0
      ? (numerator: digits, denominator: _ten.pow(scale))
      : (numerator: digits * _ten.pow(-scale), denominator: BigInt.one);
}

/// [percent] as its decimal form writes it: its digits, and how many of
/// them are after the point, a negative number where the form ends in
/// zeros it does not write (`1e21`).
({BigInt digits, int scale}) _decimalFormOf(num percent) {
  if (percent is int) return (digits: BigInt.from(percent), scale: 0);
  final [mantissa, ...exponent] = percent.toString().split('e');
  final [whole, ...fraction] = mantissa.split('.');
  final digits = fraction.isEmpty ? '' : fraction.single;
  return (
    digits: BigInt.parse('$whole$digits'),
    scale: digits.length - (exponent.isEmpty ? 0 : int.parse(exponent.single)),
  );
}

/// The base of the decimal form of a number.
final _ten = BigInt.from(_decimal);

const _decimal = 10;
