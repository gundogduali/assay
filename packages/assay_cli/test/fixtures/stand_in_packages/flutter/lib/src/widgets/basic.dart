import '../painting/basic_types.dart';
import '../painting/edge_insets.dart';
import '../rendering/flex.dart';
import '../rendering/object.dart';
import 'framework.dart';

class Center extends SingleChildRenderObjectWidget {
  const Center({super.key, super.child});

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class Align extends SingleChildRenderObjectWidget {
  const Align({super.key, super.child});

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class Padding extends SingleChildRenderObjectWidget {
  const Padding({super.key, required this.padding, super.child});

  final EdgeInsets padding;

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class SizedBox extends SingleChildRenderObjectWidget {
  const SizedBox({super.key, this.width, this.height, super.child});

  final double? width;

  final double? height;

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class Opacity extends SingleChildRenderObjectWidget {
  const Opacity({super.key, required this.opacity, super.child});

  final double opacity;

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class Flex extends MultiChildRenderObjectWidget {
  const Flex({
    super.key,
    this.direction = Axis.horizontal,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.spacing = 0.0,
    super.children,
  });

  final Axis direction;

  final MainAxisAlignment mainAxisAlignment;

  final double spacing;

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class Row extends Flex {
  const Row({super.key, super.mainAxisAlignment, super.spacing, super.children})
    : super(direction: Axis.horizontal);
}

class Column extends Flex {
  const Column({
    super.key,
    super.mainAxisAlignment,
    super.spacing,
    super.children,
  }) : super(direction: Axis.vertical);
}

class Stack extends MultiChildRenderObjectWidget {
  const Stack({super.key, super.children});

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class Wrap extends MultiChildRenderObjectWidget {
  const Wrap({super.key, super.children});

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class Flexible extends ParentDataWidget<FlexParentData> {
  const Flexible({
    super.key,
    this.flex = 1,
    this.fit = FlexFit.loose,
    required super.child,
  });

  final int flex;

  final FlexFit fit;
}

class Expanded extends Flexible {
  const Expanded({super.key, super.flex, required super.child})
    : super(fit: FlexFit.tight);
}

class Builder extends StatelessWidget {
  const Builder({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  external Widget build(BuildContext context);
}

class Semantics extends SingleChildRenderObjectWidget {
  const Semantics({super.key, super.child, this.label});

  final String? label;

  @override
  external RenderObject createRenderObject(BuildContext context);
}

class ExcludeSemantics extends SingleChildRenderObjectWidget {
  const ExcludeSemantics({super.key, super.child});

  @override
  external RenderObject createRenderObject(BuildContext context);
}
