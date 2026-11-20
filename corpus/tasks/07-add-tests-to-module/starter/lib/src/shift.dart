/// What somebody does during a shift.
enum Role { barista, kitchen, service }

/// One stretch of work of one employee.
class Shift {
  /// Creates a shift from [start] to [end].
  ///
  /// Throws an [ArgumentError] when the shift does not end after it starts,
  /// when it is longer than a day, or when [employee] is blank.
  Shift({
    required String employee,
    required this.role,
    required this.start,
    required this.end,
  }) : employee = employee.trim() {
    if (this.employee.isEmpty) {
      throw ArgumentError.value(employee, 'employee', 'must not be blank');
    }
    if (!end.isAfter(start)) {
      throw ArgumentError.value(end, 'end', 'must be after start');
    }
    if (end.difference(start) > const Duration(hours: 24)) {
      throw ArgumentError.value(end, 'end', 'a shift lasts a day at most');
    }
  }

  final String employee;
  final Role role;
  final DateTime start;
  final DateTime end;

  /// The time from start to end, breaks included.
  Duration get length => end.difference(start);

  /// The unpaid break of the shift: 30 minutes for more than 6 hours, 45
  /// minutes for more than 9 hours.
  Duration get unpaidBreak {
    if (length > const Duration(hours: 9)) return const Duration(minutes: 45);
    if (length > const Duration(hours: 6)) return const Duration(minutes: 30);
    return Duration.zero;
  }

  /// The time that is paid: the length without the unpaid break.
  Duration get paidTime => length - unpaidBreak;

  /// The calendar day the shift starts on.
  DateTime get day => DateTime(start.year, start.month, start.day);

  /// Whether this shift and [other] share any time. Two shifts that only
  /// touch, one ending when the other starts, do not overlap.
  bool overlaps(Shift other) =>
      start.isBefore(other.end) && other.start.isBefore(end);

  /// Whether the shift covers the whole time from [from] to [to].
  bool covers(DateTime from, DateTime to) =>
      !start.isAfter(from) && !end.isBefore(to);

  @override
  String toString() => '$employee ($role) ${_stamp(start)}-${_stamp(end)}';

  static String _stamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }
}
