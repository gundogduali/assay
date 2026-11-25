void check(bool ok, String message, String other) {}

String one<E>(String name, int n) {
  print(
    'x $name'
    'y',
  );
  check(
    n == 1,
    'x $name'
        'y ${name.length}',
    '-$n',
  );
  // dart format off
  if (n > 5) {
    throw ArgumentError(
        'The length '
        'is `$E`.');
  }
  if (n > 6) {
    throw ArgumentError(
        'The length '
        'is `$name`.');
  }
  final t = 'a'
      'b $E';
  // dart format on
  return t;
}
