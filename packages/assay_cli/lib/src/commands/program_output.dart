import 'dart:async';
import 'dart:io';

import 'package:assay_cli/src/printable.dart';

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
///
/// What a command writes is text for a person to read, and a text that
/// comes from what a project holds can carry characters a terminal acts
/// on. Every write passes through [printable], which shows them, so no
/// command can print one by leaving a text unchecked; the ends of the
/// lines stay. A text in a format of its own, which has its own way of
/// writing such a character, is written with [writeAsItIs].
final class ProgramOutput implements StringSink {
  /// Creates the output that writes to [sink]: a standard stream of the
  /// process, or what a test collects the text in. What [keeping] matches
  /// is written as it is: the escape codes the program draws its own
  /// colours with.
  ProgramOutput(StringSink sink, {Pattern? keeping})
    : _sink = sink,
      _keeping = keeping {
    if (sink is IOSink) {
      // A write that fails is reported here when nobody waits for the
      // stream to be flushed; unheard, it would end the program with a
      // stack trace.
      unawaited(sink.done.then((_) {}, onError: _fail));
    }
  }

  final StringSink _sink;

  final Pattern? _keeping;

  /// What the first write that failed did fail with, or `null` while none
  /// has.
  Object? _failure;

  /// Whether the output takes no more, see [end].
  var _ended = false;

  /// Whether something was written after the output took no more.
  var _leftOut = false;

  void _fail(Object failure) => _failure ??= failure;

  /// Whether everything written so far has arrived where it goes. It
  /// completes once that is known: a standard stream takes what it is
  /// given at once and writes it later. What was written after [end] has
  /// not arrived.
  Future<bool> delivered() async {
    // What is written while this waits is not what it was asked about.
    final leftOut = _leftOut;
    await _flushed();
    return _failure == null && !leftOut;
  }

  /// Makes the output take no more, and completes when what it had taken
  /// before has arrived or has failed to: what a program does that is told
  /// to end. What was written whole arrives whole, and nothing is started
  /// that the end of the program would cut short. A write after this goes
  /// nowhere.
  Future<void> end() {
    _ended = true;
    return _flushed();
  }

  /// Completes when what the sink was given has been written, or has
  /// failed to be. A stream can be flushed by one caller at a time: who
  /// asks while it is being flushed waits for the same end.
  Future<void> _flushed() =>
      _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void>? _flushing;

  Future<void> _flush() async {
    final sink = _sink;
    if (_failure != null || sink is! IOSink) return;
    try {
      await sink.flush();
    } on Object catch (failure) {
      _fail(failure);
    }
  }

  /// Hands [text] to the sink, unless the output takes no more.
  void _take(String text) {
    if (_ended) {
      _leftOut = true;
    } else {
      _sink.write(text);
    }
  }

  /// Writes [text] as it is: a report in the format of its reporter, or
  /// the answer of an agent adapter in the protocol of its agent. What
  /// made it is responsible for every character of it.
  void writeAsItIs(String text) => _take(text);

  @override
  void write(Object? object) =>
      _take(printable('$object', keepsLines: true, keeping: _keeping));

  @override
  void writeln([Object? object = '']) => write('$object\n');

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));
}
