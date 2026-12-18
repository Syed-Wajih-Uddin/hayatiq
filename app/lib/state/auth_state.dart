import 'package:flutter/foundation.dart';

import '../core/api.dart';
import '../core/storage.dart';

class LoginResult {
  final String kind; // done | twoFactor | verifyEmail
  final String? challenge;
  final String? email;
  final String? devOtp;
  LoginResult(this.kind, {this.challenge, this.email, this.devOtp});
}

class AuthState extends ChangeNotifier {
  Map<String, dynamic>? user;
  bool loading = true;

  /// Runs while the login token still works (removes this phone's alerts and alarms).
  Future<void> Function()? beforeLogout;

  bool get loggedIn => user != null;
  String get role => (user?['role'] ?? '') as String;
  String get name => (user?['name'] ?? '') as String;
  Map<String, dynamic> get patient =>
      Map<String, dynamic>.from((user?['patient'] ?? {}) as Map);

  Future<void> bootstrap() async {
    Api.I.onSessionExpired = () {
      user = null;
      notifyListeners();
    };
    if (await TokenStore.getAccess() != null) {
      try {
        final r = await Api.I.get('/auth/me');
        user = Map<String, dynamic>.from(r['user'] as Map);
      } catch (_) {
        user = null;
      }
    }
    loading = false;
    notifyListeners();
  }

  Future<LoginResult> login(String email, String password) async {
    try {
      final r = await Api.I.post('/auth/login', {
        'email': email,
        'password': password,
      });
      if (r['twoFactorRequired'] == true) {
        return LoginResult(
          'twoFactor',
          challenge: r['challengeToken'] as String,
          devOtp: r['devOtp'] as String?,
        );
      }
      await _finish(r);
      return LoginResult('done');
    } on ApiException catch (e) {
      if (e.code == 'EMAIL_NOT_VERIFIED') {
        return LoginResult(
          'verifyEmail',
          email: email,
          devOtp: e.data?['devOtp'] as String?,
        );
      }
      rethrow;
    }
  }

  Future<void> verify2fa(String challengeToken, String code) async {
    final r = await Api.I.post('/auth/verify-2fa', {
      'challengeToken': challengeToken,
      'code': code,
    });
    await _finish(r);
  }

  Future<void> _finish(Map<String, dynamic> r) async {
    await TokenStore.save(
      r['accessToken'] as String,
      r['refreshToken'] as String,
    );
    user = Map<String, dynamic>.from(r['user'] as Map);
    notifyListeners();
  }

  Future<void> reloadUser() async {
    final r = await Api.I.get('/auth/me');
    user = Map<String, dynamic>.from(r['user'] as Map);
    notifyListeners();
  }

  void setUser(Map<String, dynamic> u) {
    user = u;
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await beforeLogout?.call().timeout(const Duration(seconds: 8));
    } catch (_) {}
    final rt = await TokenStore.getRefresh();
    try {
      if (rt != null) await Api.I.post('/auth/logout', {'refreshToken': rt});
    } catch (_) {}
    await TokenStore.clear();
    user = null;
    notifyListeners();
  }
}
