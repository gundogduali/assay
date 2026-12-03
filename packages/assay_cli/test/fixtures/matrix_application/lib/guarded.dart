import 'package:flutter/material.dart';

import 'collections.dart';
import 'numbers.dart';
import 'order_card.dart';
import 'precise.dart';
import 'return_card.dart';
import 'shapes.dart';

class _Box {
  late int _size;

  int get size => _size;
}

/// A stretch from one place to another.
class Span {
  /// Creates the stretch.
  const Span(this.start, this.end);

  /// Where it starts.
  final int start;

  /// Where it ends.
  final int end;
}

/// How long [span] is.
int spanLength(Span span) {
  final from = span.start;
  final to = span.start;
  return to - from;
}

/// The first of [values] above one.
int firstAbove(List<int> values) => values.where((value) => value > 1).first;

class _Menu extends StatelessWidget {
  const _Menu();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: GestureDetector(onTap: () => Scaffold.of(context).openDrawer()),
  );
}

/// The guarded checks, for the application to name.
List<Object> get guardedCode => [
  [spanLength, firstAbove, _Box.new, (_Box box) => box.size, _Menu.new],
  preciseCode,
  collectionCode,
  numberCode,
  shapeCode,
  [OrderCard.new, ReturnCard.new],
];
