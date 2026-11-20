/// Which house rule is broken.
enum BreachKind {
  doubleBooked,
  tooLongDay,
  tooLittleRest,
  tooManyDaysInARow,
  noBarista,
}

/// One place where a roster breaks a house rule.
class Breach {
  const Breach({
    required this.kind,
    required this.day,
    required this.message,
    this.employee,
  });

  final BreachKind kind;

  /// The calendar day the breach is on.
  final DateTime day;

  /// The employee concerned, or `null` when the breach is about the café as
  /// a whole.
  final String? employee;

  final String message;

  @override
  String toString() => '$kind: $message';
}
