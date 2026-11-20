import 'package:flutter/material.dart';

import '../data/book_store.dart';
import '../models/book.dart';
import 'add_book_screen.dart';

class BookListScreen extends StatelessWidget {
  const BookListScreen({super.key, required this.store});

  final BookStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reading list')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final books = store.books;
          if (books.isEmpty) {
            return const Center(
              child: Text('No books yet. Suggest the first one.'),
            );
          }
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '${store.finishedCount} of ${books.length} finished',
                  key: const Key('summary'),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: books.length,
                  itemBuilder: (context, index) =>
                      _BookTile(store: store, book: books[index]),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Suggest a book',
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => AddBookScreen(store: store),
          ),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({required this.store, required this.book});

  final BookStore store;
  final Book book;

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(book.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Theme.of(context).colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: const Icon(Icons.delete_outline),
      ),
      onDismissed: (_) {
        final removed = store.remove(book.id);
        if (removed == null) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Removed "${removed.title}"'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => store.restore(removed),
            ),
          ),
        );
      },
      child: CheckboxListTile(
        value: book.finished,
        onChanged: (value) =>
            store.setFinished(book.id, finished: value ?? false),
        title: Text(
          book.title,
          style: book.finished
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: Text('${book.author} · suggested by ${book.suggestedBy}'),
      ),
    );
  }
}
