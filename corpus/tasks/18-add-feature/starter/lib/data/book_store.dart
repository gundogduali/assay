import 'package:flutter/foundation.dart';

import '../models/book.dart';

/// The books of the group, kept in memory.
class BookStore extends ChangeNotifier {
  BookStore();

  factory BookStore.withSamples() {
    return BookStore()
      ..add(
        title: 'The Summer Book',
        author: 'Tove Jansson',
        suggestedBy: 'Ines',
      )
      ..add(
        title: 'A Month in the Country',
        author: 'J. L. Carr',
        suggestedBy: 'Paul',
      )
      ..add(title: 'Stoner', author: 'John Williams', suggestedBy: 'Ines');
  }

  final List<Book> _books = [];
  int _nextId = 1;

  /// The books, unfinished ones first, each group in the order they were
  /// added.
  List<Book> get books => [
    ..._books.where((book) => !book.finished),
    ..._books.where((book) => book.finished),
  ];

  int get finishedCount => _books.where((book) => book.finished).length;

  Book add({
    required String title,
    required String author,
    required String suggestedBy,
  }) {
    final book = Book(
      id: _nextId++,
      title: title.trim(),
      author: author.trim(),
      suggestedBy: suggestedBy.trim(),
    );
    _books.add(book);
    notifyListeners();
    return book;
  }

  void setFinished(int id, {required bool finished}) {
    final index = _books.indexWhere((book) => book.id == id);
    if (index < 0) return;
    _books[index] = _books[index].copyWith(finished: finished);
    notifyListeners();
  }

  /// Removes the book and returns it, so that the removal can be undone
  /// with [restore].
  Book? remove(int id) {
    final index = _books.indexWhere((book) => book.id == id);
    if (index < 0) return null;
    final book = _books.removeAt(index);
    notifyListeners();
    return book;
  }

  void restore(Book book) {
    if (_books.any((known) => known.id == book.id)) return;
    final index = _books.indexWhere((known) => known.id > book.id);
    if (index < 0) {
      _books.add(book);
    } else {
      _books.insert(index, book);
    }
    notifyListeners();
  }
}
