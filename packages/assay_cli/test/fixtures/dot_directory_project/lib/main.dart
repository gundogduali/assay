import '.impl/hidden.dart';

int lengthOf(String? text) => text!.length + hiddenLength(text);
