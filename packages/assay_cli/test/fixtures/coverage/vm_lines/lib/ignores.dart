int a(int x) {
  print(x); // coverage:ignore-line
  print(x); //coverage:ignore-line
  // dart format off
  print(x); /// coverage:ignore-line
  // dart format on
  print(x); // coverage:ignore-line because it is a log
  print(x); // coverage:ignore-line, because
  print(x); // coverage: ignore-line
  print(x); // COVERAGE:IGNORE-LINE
  print('// coverage:ignore-line');
  print(x); // coverage:ignore-lines
  print(x); /* coverage:ignore-line */
  print(x);
  // coverage:ignore-start
  print(x);
  print(x);
  // coverage:ignore-end
  print(x);
  print(x); // coverage:ignore-start
  print(x); // coverage:ignore-line
  print(x); // coverage:ignore-end
  print(x);
  final text = '''
// coverage:ignore-line''';
  print(text);
  return x;
}
