import '../scheduler/ticker.dart';
import 'framework.dart';

mixin SingleTickerProviderStateMixin<T extends StatefulWidget> on State<T>
    implements TickerProvider {
  @override
  external Ticker createTicker(TickerCallback onTick);

  @override
  external void dispose();
}

mixin TickerProviderStateMixin<T extends StatefulWidget> on State<T>
    implements TickerProvider {
  @override
  external Ticker createTicker(TickerCallback onTick);

  @override
  external void dispose();
}
