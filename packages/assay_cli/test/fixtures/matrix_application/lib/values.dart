/// The value [text] was decoded to.
dynamic decoded(String text) => text;

/// How long [text] is.
int lengthOf(String? text) => text!.length;

/// How long to wait before the attempt [attempt].
Duration timeoutFor(int attempt) => Duration(seconds: attempt * 30);

/// How often a request was tried again.
var retries = 0;

/// A name that is set once before it is read.
class Named {
  /// The name.
  late String name;
}
