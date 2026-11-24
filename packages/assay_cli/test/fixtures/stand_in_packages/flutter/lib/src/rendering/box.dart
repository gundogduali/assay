import 'object.dart';

class Size {
  const Size(this.width, this.height);

  final double width;

  final double height;
}

abstract class RenderBox extends RenderObject {
  external Size get size;
}

class RenderProxyBox extends RenderBox {
  external RenderProxyBox([RenderBox? child]);
}
