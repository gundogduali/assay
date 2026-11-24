import '../animation/animation.dart';
import '../foundation/key.dart';
import 'framework.dart';

abstract class ImageProvider<T extends Object> {
  const ImageProvider();
}

class AssetImage extends ImageProvider<AssetImage> {
  const AssetImage(this.assetName);

  final String assetName;
}

class Image extends StatefulWidget {
  const Image({
    super.key,
    required this.image,
    this.width,
    this.opacity,
    this.semanticLabel,
  });

  external Image.asset(
    String name, {
    Key? key,
    double? width,
    Animation<double>? opacity,
    String? semanticLabel,
  });

  external Image.network(
    String src, {
    Key? key,
    double? width,
    Animation<double>? opacity,
    String? semanticLabel,
  });

  final ImageProvider image;

  final double? width;

  final Animation<double>? opacity;

  final String? semanticLabel;

  @override
  external State<Image> createState();
}
