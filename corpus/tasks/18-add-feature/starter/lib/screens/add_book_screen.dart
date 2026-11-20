import 'package:flutter/material.dart';

import '../data/book_store.dart';

class AddBookScreen extends StatefulWidget {
  const AddBookScreen({super.key, required this.store});

  final BookStore store;

  @override
  State<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends State<AddBookScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _author = TextEditingController();
  final _suggestedBy = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    _suggestedBy.dispose();
    super.dispose();
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) return 'Please fill this in';
    return null;
  }

  void _save() {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    widget.store.add(
      title: _title.text,
      author: _author.text,
      suggestedBy: _suggestedBy.text,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Suggest a book')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Title'),
              textInputAction: TextInputAction.next,
              validator: _required,
            ),
            TextFormField(
              controller: _author,
              decoration: const InputDecoration(labelText: 'Author'),
              textInputAction: TextInputAction.next,
              validator: _required,
            ),
            TextFormField(
              controller: _suggestedBy,
              decoration: const InputDecoration(labelText: 'Suggested by'),
              textInputAction: TextInputAction.done,
              validator: _required,
              onFieldSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _save, child: const Text('Add to list')),
          ],
        ),
      ),
    );
  }
}
