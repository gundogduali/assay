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

  Widget _counted() => Text('$_searches');

  @override
  Widget build(BuildContext context) {
    final note = TextEditingController();
    return GestureDetector(
      onTap: _search,
      child: Column(children: [_counted(), Text('${_query.text}${note.text}')]),
    );
  }
}
