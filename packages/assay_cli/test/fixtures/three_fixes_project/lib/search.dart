import 'package:flutter/widgets.dart';

/// A field to search in, and how often it was searched.
class Search extends StatefulWidget {
  /// Creates the search field.
  const Search({super.key});

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  final _query = TextEditingController();
  int _searches = 0;

  Future<void> _search() async {
    await Future<void>.delayed(Duration.zero);
    setState(() {
      _searches += 1;
    });
  }

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: _search, child: Text('$_searches ${_query.text}'));
}

/// How many searches [counts] add up to.
int total(List<int> counts) {
  var sum = 0;
  // sum = counts.first;
  for (final count in counts) {
    sum += count;
  }
  return sum;
}
