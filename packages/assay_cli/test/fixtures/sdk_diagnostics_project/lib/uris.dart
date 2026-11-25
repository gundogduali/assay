import 'src/state.dart' if (dart.library.io) 'src//io_state.dart';
import 'src/\x2fstate.dart' as escaped;
import 'src//state.dart' as doubled;

export 'src///state.dart';

part 'src/parts//piece.dart';

int read() => counter + escaped.counter + doubled.counter + piece;
