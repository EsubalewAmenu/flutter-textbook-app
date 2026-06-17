import 'package:shared_preferences/shared_preferences.dart';

export 'local_catalog_store.dart';

class LocalStorage {
  static final LocalStorage _instance = LocalStorage._privateConstructor();

  factory LocalStorage() {
    return _instance;
  }

  SharedPreferences? _prefs;

  LocalStorage._privateConstructor() {
    SharedPreferences.getInstance().then((prefs) {
      _prefs = prefs;
    });
  }

  SharedPreferences? getSharedPreferences() {
    return _prefs;
  }
}
