import 'copies.dart';
import 'flow.dart';
import 'guarded.dart';
import 'layout.dart';
import 'needless.dart';
import 'patterns.dart';
import 'style.dart';

/// The total of [items] up to [count], which never ends.
int stepped(List<int> items, int count) {
  var total = 0;
  var step = 0;
  for (var index = 0; index < count; step++) {
    total += items[step];
  }
  return total;
}

/// The first even one of [items], or zero.
int firstEven(List<int> items) {
  for (final item in items) {
    if (item.isEven) return item;
    return 0;
  }
  return 0;
}

/// [names] added to [into] where there are none.
void collected(List<String> names, List<String> into) {
  if (names.isEmpty) {
    for (final name in names) {
      into.add('$name.');
    }
  }
}

/// The first of [scores], once for each score.
int repeatedFirst(List<int> scores) {
  var total = 0;
  for (var index = 0; index < scores.length; index++) {
    total += scores[0];
  }
  return total;
}

/// The functions of control flow, for the application to name.
List<Object> get controlFlow => [
  checked,
  titled,
  hintOf,
  shownName,
  settle,
  stepped,
  firstEven,
  collected,
  repeatedFirst,
  classMembers,
  needlessCode,
  styleCode,
  patternsCode,
  layoutParts,
  guardedCode,
];
