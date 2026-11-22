import '../foundation/change_notifier.dart';

class FocusNode with ChangeNotifier {
  external FocusNode({
    String? debugLabel,
    bool skipTraversal = false,
    bool canRequestFocus = true,
  });

  external bool get hasFocus;

  external void requestFocus([FocusNode? node]);

  external void unfocus();

  @override
  external void dispose();
}

class FocusScopeNode extends FocusNode {
  external FocusScopeNode({String? debugLabel});
}
