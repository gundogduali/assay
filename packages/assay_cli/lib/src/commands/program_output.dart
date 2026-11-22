import 'dart:async';
import 'dart:io';

/// Standard output or standard error of the program, as the commands write
/// to it.
///
/// What reads the output of a program can go before the program has
/// written, as the reader at the other end of a pipe does that reads one
/// line, and the output can be closed from the start. A write then fails,
/// and it fails later than the call that wrote. Here that failure ends
/// nothing: what is written after it goes nowhere, the command runs to its
/// end, and the program ends with the exit code its command gives.
/// [delivered] says whether what was written has arrived, for a command
/// that has to know.
final class ProgramOutput implements StringSink {
  /// Creates the output that writes to [sink]: a standard stream of the
  /// process, or what a test collects the text in.
  ProgramOutput(StringSink sink) : _sink = sink {
    if (sink is IOSink) {
      // A write that fails is reported here when nobody waits for the
      // stream to be flushed; unheard, it would end the program with a
      // stack trace.
      unawaited(sink.done.then((_) {}, onError: _fail));
    }
  }

  final StringSink _sink;

  /// What the first write that failed did fail with, or `null` while none
  /// has.
  Object? _failure;

  void _fail(Object failure) => _failure ??= failure;

  /// Whether everything written so far has arrived where it goes. It
  /// completes once that is known: a standard stream takes what it is
  /// given at once and writes it later.
  Future<bool> delivered() async {
    final sink = _sink;
    if (_failure == null && sink is IOSink) {
      try {
        await sink.flush();
      } on Object catch (failure) {
        _fail(failure);
      }
    }
    return _failure == null;
  }

  @override
  void write(Object? object) => _sink.write(object);

  @override
  void writeln([Object? object = '']) => _sink.writeln(object);

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _sink.writeAll(objects, separator);

  @override
  void writeCharCode(int charCode) => _sink.writeCharCode(charCode);
}
