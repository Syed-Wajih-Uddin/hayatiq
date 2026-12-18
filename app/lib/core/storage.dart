import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStore {
  static const FlutterSecureStorage _s = FlutterSecureStorage();

  static Future<void> save(String access, String refresh) async {
    await _s.write(key: 'access', value: access);
    await _s.write(key: 'refresh', value: refresh);
  }

  static Future<String?> getAccess() => _s.read(key: 'access');
  static Future<String?> getRefresh() => _s.read(key: 'refresh');
  static Future<void> clear() => _s.deleteAll();
}
