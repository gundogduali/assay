import 'package:flutter/widgets.dart';

/// A dot that paints a colour.
class RenderDot extends RenderBox {
  /// Creates the dot.
  RenderDot({required int color}) : _color = color;

  int _color;

  /// The colour of the dot.
  int get color => _color;
  set color(int value) {
    _color = value;
    markNeedsPaint();
  }
}

/// The widget of a dot.
class Dot extends LeafRenderObjectWidget {
  /// Creates the widget.
  const Dot({super.key, required this.color});

  /// The colour of the dot.
  final int color;

  @override
  RenderDot createRenderObject(BuildContext context) => RenderDot(color: color);
}

/// A label whose state holds nothing.
class _Label extends StatefulWidget {
  /// Creates the label.
  const _Label();

  @override
  State<_Label> createState() => _LabelState();
}

class _LabelState extends State<_Label> {
  @override
  Widget build(BuildContext context) => Text('${RenderDot(color: 0).color}');
}

/// The label, for the application to name.
Object get label => _Label.new;
