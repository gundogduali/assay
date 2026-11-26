import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

import 'checks.dart';
import 'errors.dart';
import 'futures.dart';
import 'greetings.dart';
import 'images.dart';
import 'limits.dart';
import 'long_function.dart';
import 'loops.dart';
import 'render.dart';
import 'screens.dart';
import 'search.dart';
import 'security.dart';
import 'types.dart';
import 'values.dart';
import 'widgets.dart';

Future<void> main() async {
  await EasyLocalization.ensureInitialized();
  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en')],
      path: 'assets/translations',
      child: const App(),
    ),
  );
}

/// The application.
class App extends StatelessWidget {
  /// Creates the application.
  const App({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(greet('world')),
      Text(farewell('world')),
      Text('title'.tr()),
      Text('$logo $icon ${decoded('x')} ${raw('y')} ${lengthOf(null)}'),
      Text('${timeoutFor(retries)} ${(Named()..name = 'n').name}'),
      Text('${parsed('1')} ${notYet()} ${status(paid: true)}'),
      Text('${total([retries])} ${labelOf('code', retries)}'),
      Text('${address('a', 'b', 'c', 'd', 'e', 'f', 'g')} ${sumOf([])}'),
      Text('${isEarly('a')} ${song()} ${marksOf([], 0, 1)}'),
      Text('${Size(1, 2).width} ${Size(1, 2).height} ${Size(1, 2).area}'),
      Text('${same(retries)} ${scores('a')} ${marked(true)} ${next(null)}'),
      Text('${unchanged([], [])} ${allowed(true)} ${known('a')}'),
      Text('${deepened(Box()).depth} ${next(1)}'),
      Text('${isName(1)} ${tagsOf('[]')} ${inMeters(1)} ${stageOf(0)}'),
      Text('${labelOfStage(Stage.open)} ${shown<int>(1)}'),
      Text('${Order(Stage.open, DateTime(retries)).toJson()}'),
      Text('${[safeCountOf, cachedOf, complete, countsText].length}'),
      Text('${[seedText, cartText, pay, greetingOf, flattened].length}'),
      Text('${[recount, Point.new, Shelf<int>.new].length}'),
      Text('${[Badge.new, Follower.new, label, rows, Dot.new].length}'),
      Text('${controlFlow.length} ${securityCode.length}'),
      const Search(),
      const Deep(),
    ],
  );
}
