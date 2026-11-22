typedef TickerCallback = void Function(Duration elapsed);

abstract class TickerProvider {
  const TickerProvider();

  Ticker createTicker(TickerCallback onTick);
}

class Ticker {
  external Ticker(TickerCallback onTick, {String? debugLabel});

  external bool get isActive;

  external TickerFuture start();

  external void stop({bool canceled = false});

  external void dispose();
}

abstract class TickerFuture implements Future<void> {
  Future<void> get orCancel;
}
