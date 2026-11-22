import '../foundation/change_notifier.dart';

class ScrollController extends ChangeNotifier {
  external ScrollController({
    double initialScrollOffset = 0.0,
    bool keepScrollOffset = true,
    String? debugLabel,
  });

  external bool get hasClients;

  external double get offset;

  external void jumpTo(double value);
}
