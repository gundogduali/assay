import '../widgets/framework.dart';

class ThemeData {
  external factory ThemeData();

  external factory ThemeData.dark();

  external ThemeData copyWith();
}

class Theme extends StatelessWidget {
  const Theme({super.key, required this.data, required this.child});

  final ThemeData data;

  final Widget child;

  external static ThemeData of(BuildContext context);

  @override
  external Widget build(BuildContext context);
}
