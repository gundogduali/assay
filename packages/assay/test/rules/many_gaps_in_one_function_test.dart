/// How long the fix of `setstate_after_await` takes to say where it is
/// available, for a function that holds many gaps and many `setState`
/// calls: what it works out for one violation of a function body serves
/// every other violation of that body, so the time grows with the square of
/// their number, one walk of the body for each gap, and not with its cube.
///
/// A time is never held to a limit of its own here, since the machine that
/// runs the tests can be busy: the time for one function of many violations
/// is held against the time for as many violations in several functions of
/// a few each, taken in the same moment.
@Timeout(Duration(minutes: 5))
library;

import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// How many violations each function of the file of few holds.
const _few = 25;

/// How many functions the file of few holds, and how many times as many
/// violations the one function of the file of many holds.
const _times = 8;

/// How many times as long the file of many may take as the file of few.
/// A time that grows with the square of the number of violations of one
/// body takes [_times] times as long, and one that grows with its cube
/// takes the square of [_times].
const int _generous = _times * 2;

/// A State whose methods, one for each of [counts], each hold as many gaps,
/// each with a `setState` call after it.
String _stateWith(List<int> counts) =>
    '''
import 'package:flutter/widgets.dart';

class Many extends StatefulWidget {
  const Many({super.key});

  @override
  State<Many> createState() => _ManyState();
}

class _ManyState extends State<Many> {
  int _count = 0;

${[for (final (index, count) in counts.indexed) '''
  Future<void> run$index() async {
${'    await Future<void>.delayed(Duration.zero);\n    setState(() => _count++);\n' * count}  }
'''].join('\n')}
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''';

/// How long the fix of [rule] takes to say for each violation of
/// [source], of which there are [count], whether it is available, which it
/// is for each of them. Each source is resolved in an analyzer host of its
/// own.
Future<Duration> _timeOf(Rule rule, String source, int count) async {
  var elapsed = Duration.zero;
  await inAnalyzerHost(rule, (host) async {
    final violations = host.violationsAmong(await host.diagnosticsOf(source));
    expect(violations, hasLength(count));
    final unit = ResolvedUnit.of(host.result);
    final parameters = RuleParameters(rule.parameterSchema);
    final fix = rule.fix ?? fail('The rule ${rule.name} has no fix.');
    final watch = Stopwatch()..start();
    final available = [
      for (final violation in violations)
        fix.isAvailableAt(
          FixSite(
            unit: unit,
            offset: violation.offset,
            length: violation.length,
            parameters: parameters,
          ),
        ),
    ];
    watch.stop();
    expect(available, everyElement(isTrue));
    elapsed = watch.elapsed;
  });
  return elapsed;
}

void main() {
  test('the fix of setstate_after_await says where it is available, for '
      'the violations of one function, in a time that grows with the '
      'square of their number and not with its cube', () async {
    const rule = SetstateAfterAwait();
    // Once before the clock runs, so that nothing is compiled under it.
    await _timeOf(rule, _stateWith([_few]), _few);
    final ofFew = await _timeOf(
      rule,
      _stateWith(List.filled(_times, _few)),
      _few * _times,
    );
    final ofMany = await _timeOf(
      rule,
      _stateWith([_few * _times]),
      _few * _times,
    );

    expect(
      ofMany,
      lessThan(ofFew * _generous),
      reason:
          'One function of ${_few * _times} violations took $ofMany, and '
          '$_times functions of $_few violations took $ofFew.',
    );
  });
}
