import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
// Test the plugin's eager cache separately from its simulated durable store.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class RecordPreferencesFake extends InMemorySharedPreferencesStore {
  RecordPreferencesFake(Map<String, Object> initial)
      : super.withData({
          for (final entry in initial.entries)
            'flutter.${entry.key}': entry.value,
        });

  final writes = <String>[];
  FutureOr<bool> Function(String key, Object value)? beforeWrite;
  bool cacheBeforeCommit = false;
  final _nativeWrites = <String, Object>{};
  int reads = 0;

  /// A new plugin instance/process, preserving only simulated disk contents.
  void install() {
    _nativeWrites.clear();
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = this;
  }

  Future<Object?> persisted(String key) async =>
      (await super.getAll())['flutter.$key'];

  @override
  Future<Map<String, Object>> getAll() async {
    reads++;
    return {...await super.getAll(), ..._nativeWrites};
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final unprefixed = key.substring('flutter.'.length);
    writes.add(unprefixed);
    if (cacheBeforeCommit) _nativeWrites[key] = value;
    if (!await (beforeWrite?.call(unprefixed, value) ?? true)) return false;
    return super.setValue(valueType, key, value);
  }
}
