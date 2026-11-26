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

class NetworkImage extends ImageProvider<NetworkImage> {
  const NetworkImage(this.url, {this.scale = 1.0, this.headers});

  final String url;

  final double scale;

  final Map<String, String>? headers;
}

class Image extends StatefulWidget {
  const Image({
    super.key,
    required this.image,
    this.width,
    this.opacity,
    this.semanticLabel,
    this.excludeFromSemantics = false,
  });

  external Image.asset(
    String name, {
    Key? key,
    double? width,
    Animation<double>? opacity,
    String? semanticLabel,
    bool excludeFromSemantics,
  });

  external Image.network(
    String src, {
    Key? key,
    double? width,
    Animation<double>? opacity,
    String? semanticLabel,
    bool excludeFromSemantics,
  });

  final ImageProvider image;

  final double? width;

  final Animation<double>? opacity;

  final String? semanticLabel;

  final bool excludeFromSemantics;

  @override
  external State<Image> createState();
}
