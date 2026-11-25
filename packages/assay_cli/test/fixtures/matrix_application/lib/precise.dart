/// A place of the application.
enum Place {
  home('/'),
  lists('/lists'),
  detail('/lists');

  const Place(this.path);

  /// Where the place is.
  final String path;
}

const _titles = {Place.home: 'Home', Place.lists: 'Lists'};

/// The title of [place].
String titleOf(Place place) => _titles[place] as String;

/// Where native code enters.
@pragma('vm:entry_point')
int entered() => 0;

/// [items] after themselves.
void repeated(List<int> items) => items.addAll(items);

/// What [load] gives, twice.
Future<int> loadedTwice(Future<int> Function() load) async {
  final early = load();
  final later = await load();
  return later + await early;
}

/// Counts what a stream gives, until it is closed.
class Tally {
  /// Starts counting [ticks].
  Tally(Stream<int> ticks) {
    ticks.listen(_add);
  }

  var _seen = 0;

  void _add(int tick) => _seen += tick;

  /// Stops counting.
  void close() => _seen = 0;
}

/// The precise checks of Dart, for the application to name.
List<Object> get preciseCode => [
  [titleOf, entered, repeated, loadedTwice, Tally.new, Place.detail],
  [(Tally tally) => tally.close()],
];
