import 'package:flutter/widgets.dart';

/// A screen whose widgets are nested eleven deep.
class Deep extends StatelessWidget {
  /// Creates the screen.
  const Deep({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Center(
      child: Center(
        child: Center(
          child: Center(
            child: Center(
              child: Center(
                child: Center(
                  child: Center(child: Center(child: Text('deep'))),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A list inside a scrollable, which builds every row at once.
class _Rows extends StatelessWidget {
  /// Creates the list.
  const _Rows();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      children: [
        ListView(shrinkWrap: true, children: const [Text('row')]),
      ],
    ),
  );
}

/// The rows, for the application to name.
Object get rows => _Rows.new;
