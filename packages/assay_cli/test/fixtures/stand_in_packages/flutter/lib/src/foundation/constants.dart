const bool kReleaseMode = bool.fromEnvironment('dart.vm.product');

const bool kProfileMode = bool.fromEnvironment('dart.vm.profile');

const bool kDebugMode = !kReleaseMode && !kProfileMode;

const bool kIsWeb = bool.fromEnvironment('dart.library.js_interop');
