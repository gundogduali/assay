import 'framework.dart';

class Center extends SingleChildRenderObjectWidget {
  const Center({super.key, super.child});
}

class SizedBox extends SingleChildRenderObjectWidget {
  const SizedBox({super.key, this.width, this.height, super.child});

  final double? width;

  final double? height;
}

class Flex extends MultiChildRenderObjectWidget {
  const Flex({super.key, super.children});
}

class Row extends Flex {
  const Row({super.key, super.children});
}

class Column extends Flex {
  const Column({super.key, super.children});
}

class Expanded extends ProxyWidget {
  const Expanded({super.key, this.flex = 1, required super.child});

  final int flex;
}

class Builder extends StatelessWidget {
  const Builder({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  external Widget build(BuildContext context);
}
