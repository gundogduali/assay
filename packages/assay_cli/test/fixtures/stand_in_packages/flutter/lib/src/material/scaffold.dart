import '../widgets/framework.dart';

class Scaffold extends StatefulWidget {
  const Scaffold({super.key, this.body, this.floatingActionButton});

  final Widget? body;

  final Widget? floatingActionButton;

  external static ScaffoldState of(BuildContext context);

  external static ScaffoldState? maybeOf(BuildContext context);

  @override
  external State<Scaffold> createState();
}

abstract class ScaffoldState extends State<Scaffold> {
  external void openDrawer();
}
