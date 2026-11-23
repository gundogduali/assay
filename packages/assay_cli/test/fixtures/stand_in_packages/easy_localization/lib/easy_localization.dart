/// A stand-in for the easy_localization library: declarations only.
library;

import 'package:flutter/widgets.dart';

class EasyLocalization extends StatefulWidget {
  const EasyLocalization({
    super.key,
    required this.child,
    required this.supportedLocales,
    required this.path,
    this.fallbackLocale,
    this.startLocale,
    this.useOnlyLangCode = false,
    this.assetLoader = const RootBundleAssetLoader(),
  });

  final Widget child;

  final List<Locale> supportedLocales;

  final String path;

  final Locale? fallbackLocale;

  final Locale? startLocale;

  final bool useOnlyLangCode;

  final AssetLoader assetLoader;

  external static Future<void> ensureInitialized();

  @override
  external State<EasyLocalization> createState();
}

abstract class AssetLoader {
  const AssetLoader();

  Future<Map<String, dynamic>?> load(String path, Locale locale);
}

class RootBundleAssetLoader extends AssetLoader {
  const RootBundleAssetLoader();

  @override
  external Future<Map<String, dynamic>?> load(String path, Locale locale);
}

external String tr(
  String key, {
  BuildContext? context,
  List<String>? args,
  Map<String, String>? namedArgs,
  String? gender,
});

external String plural(
  String key,
  num value, {
  BuildContext? context,
  List<String>? args,
  Map<String, String>? namedArgs,
  String? name,
});

extension StringTranslateExtension on String {
  external String tr({
    List<String>? args,
    Map<String, String>? namedArgs,
    String? gender,
  });

  external String plural(
    num value, {
    List<String>? args,
    Map<String, String>? namedArgs,
    String? name,
  });
}

extension BuildContextEasyLocalizationExtension on BuildContext {
  external Locale get locale;

  external String tr(
    String key, {
    List<String>? args,
    Map<String, String>? namedArgs,
    String? gender,
  });

  external String plural(
    String key,
    num number, {
    List<String>? args,
    Map<String, String>? namedArgs,
    String? name,
  });
}
