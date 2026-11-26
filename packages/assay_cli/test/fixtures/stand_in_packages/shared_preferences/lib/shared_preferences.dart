/// A stand-in for the shared_preferences library: declarations only.
library;

class SharedPreferences {
  external static Future<SharedPreferences> getInstance();

  external Set<String> getKeys();

  external Object? get(String key);

  external bool? getBool(String key);

  external int? getInt(String key);

  external double? getDouble(String key);

  external String? getString(String key);

  external List<String>? getStringList(String key);

  external bool containsKey(String key);

  external Future<bool> setBool(String key, bool value);

  external Future<bool> setInt(String key, int value);

  external Future<bool> setDouble(String key, double value);

  external Future<bool> setString(String key, String value);

  external Future<bool> setStringList(String key, List<String> value);

  external Future<bool> remove(String key);

  external Future<bool> clear();

  external Future<void> reload();
}

class SharedPreferencesOptions {
  const SharedPreferencesOptions();
}

class SharedPreferencesAsync {
  external SharedPreferencesAsync({
    SharedPreferencesOptions options = const SharedPreferencesOptions(),
  });

  external Future<Set<String>> getKeys({Set<String>? allowList});

  external Future<bool?> getBool(String key);

  external Future<int?> getInt(String key);

  external Future<double?> getDouble(String key);

  external Future<String?> getString(String key);

  external Future<List<String>?> getStringList(String key);

  external Future<bool> containsKey(String key);

  external Future<void> setBool(String key, bool value);

  external Future<void> setInt(String key, int value);

  external Future<void> setDouble(String key, double value);

  external Future<void> setString(String key, String value);

  external Future<void> setStringList(String key, List<String> value);

  external Future<void> remove(String key);

  external Future<void> clear({Set<String>? allowList});
}

class SharedPreferencesWithCacheOptions {
  const SharedPreferencesWithCacheOptions({this.allowList});

  final Set<String>? allowList;
}

class SharedPreferencesWithCache {
  external static Future<SharedPreferencesWithCache> create({
    SharedPreferencesOptions sharedPreferencesOptions =
        const SharedPreferencesOptions(),
    required SharedPreferencesWithCacheOptions cacheOptions,
    Map<String, Object?>? cache,
  });

  external Set<String> get keys;

  external Object? get(String key);

  external bool? getBool(String key);

  external int? getInt(String key);

  external double? getDouble(String key);

  external String? getString(String key);

  external List<String>? getStringList(String key);

  external bool containsKey(String key);

  external Future<void> setBool(String key, bool value);

  external Future<void> setInt(String key, int value);

  external Future<void> setDouble(String key, double value);

  external Future<void> setString(String key, String value);

  external Future<void> setStringList(String key, List<String> value);

  external Future<void> remove(String key);

  external Future<void> clear();
}
