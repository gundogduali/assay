import 'package:flutter/material.dart';

import 'data/book_store.dart';
import 'screens/book_list_screen.dart';

class ReadingListApp extends StatelessWidget {
  const ReadingListApp({super.key, required this.store});

  final BookStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Reading list',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: BookListScreen(store: store),
    );
  }
}
