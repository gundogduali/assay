import '../foundation/change_notifier.dart';
import '../scheduler/ticker.dart';

class TabController extends ChangeNotifier {
  external TabController({
    int initialIndex = 0,
    required int length,
    required TickerProvider vsync,
  });

  external int get index;

  external set index(int value);
}
