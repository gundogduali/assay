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

/// A whole in percent.
final _hundred = BigInt.from(_whole);

const _whole = 100;

/// [percent], a number from 0 to 100, as the fraction its decimal form
/// writes: 69.9 is 699/10, which no double holds.
({BigInt numerator, BigInt denominator}) _exactly(num percent) {
  if (percent is int) {
    return (numerator: BigInt.from(percent), denominator: BigInt.one);
  }
  final [mantissa, ...exponent] = percent.toString().split('e');
  final [whole, ...fraction] = mantissa.split('.');
  final digits = fraction.isEmpty ? '' : fraction.single;
  final scale =
      digits.length - (exponent.isEmpty ? 0 : int.parse(exponent.single));
  final numerator = BigInt.parse('$whole$digits');
  return scale >= 0
      ? (numerator: numerator, denominator: _ten.pow(scale))
      : (numerator: numerator * _ten.pow(-scale), denominator: BigInt.one);
}

/// The base of the decimal form of a number.
final _ten = BigInt.from(_decimal);

const _decimal = 10;
