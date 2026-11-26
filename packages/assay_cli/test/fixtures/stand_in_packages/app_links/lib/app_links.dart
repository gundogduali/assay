/// A stand-in for the app_links library: declarations only.
library;

class AppLinks {
  external factory AppLinks();

  external Future<Uri?> getInitialLink();

  external Future<String?> getInitialLinkString();

  external Future<Uri?> getLatestLink();

  external Future<String?> getLatestLinkString();

  external Stream<String> get stringLinkStream;

  external Stream<Uri> get uriLinkStream;
}
