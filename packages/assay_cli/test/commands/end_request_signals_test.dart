/// Which signals the program listens for to end, by the operating system,
/// and that a failure to hear one ends nothing.
library;

import 'dart:async';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

void main() {
  test('the program ends on the interrupt and the request to terminate, '
      'and on Windows, which lets a program hear the interrupt alone, on '
      'the interrupt', () {
    expect(signalsToEndOn(isWindows: false), [
      ProcessSignal.sigint,
      ProcessSignal.sigterm,
    ]);
    expect(signalsToEndOn(isWindows: true), [ProcessSignal.sigint]);
  });

  test('an error the stream of a signal gives, after the listening has '
      'begun, ends the listening and nothing else', () async {
    final uncaught = <Object>[];
    final heard = <ProcessSignal>[];
    final requests = StreamController<ProcessSignal>();

    await runZonedGuarded(() async {
      listenToEndRequests(requests.stream, heard.add);
      requests
        ..addError(const SignalException('Failed to listen for SIGTERM'))
        ..add(ProcessSignal.sigint);
      await requests.close();
    }, (error, _) => uncaught.add(error));
    await pumpEventQueue();

    expect(uncaught, isEmpty);
    expect(heard, isEmpty);
  });
}
