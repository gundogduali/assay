import 'framework.dart';

typedef AsyncWidgetBuilder<T> =
    Widget Function(BuildContext context, AsyncSnapshot<T> snapshot);

class AsyncSnapshot<T> {
  external bool get hasData;

  external bool get hasError;

  external T? get data;

  external Object? get error;
}

class FutureBuilder<T> extends StatefulWidget {
  const FutureBuilder({
    super.key,
    required this.future,
    this.initialData,
    required this.builder,
  });

  final Future<T>? future;

  final T? initialData;

  final AsyncWidgetBuilder<T> builder;

  @override
  external State<FutureBuilder<T>> createState();
}

class StreamBuilder<T> extends StatefulWidget {
  const StreamBuilder({
    super.key,
    required this.stream,
    this.initialData,
    required this.builder,
  });

  final Stream<T>? stream;

  final T? initialData;

  final AsyncWidgetBuilder<T> builder;

  @override
  external State<StreamBuilder<T>> createState();
}
