abstract class ParentData {
  const ParentData();
}

abstract class RenderObject {
  external void markNeedsLayout();

  external void markNeedsPaint();

  external void markNeedsCompositingBitsUpdate();

  external void markNeedsSemanticsUpdate();
}
