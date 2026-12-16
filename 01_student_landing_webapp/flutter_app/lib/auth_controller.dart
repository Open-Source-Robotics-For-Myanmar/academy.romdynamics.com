/** Authentication state and persistence. */

import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';
import 'models.dart';

class AuthController extends ChangeNotifier {
  AuthController(this._service);

  final AuthService _service;

  static const String _tokenKey = 'romdynamics.auth.token';
  static const String _userKey = 'romdynamics.auth.user';

  String? _accessToken;
  User? _user;
  bool _restoring = false;
  bool _busy = false;
  String? _error;

  User? get user => _user;
  String? get accessToken => _accessToken;
  bool get isAuthenticated => _accessToken != null && _user != null;
  bool get busy => _busy;
  bool get restoring => _restoring;
  String? get error => _error;

  Future<void> restore() async {
    if (_restoring) return;
    _restoring = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_tokenKey);
      final storedUser = prefs.getString(_userKey);
      if (token == null || token.isEmpty) {
        _accessToken = null;
        _user = null;
      } else {
        _accessToken = token;
        if (storedUser != null) {
          try {
            _user = User.fromJson(
              Map<String, dynamic>.from(jsonDecode(storedUser) as Map),
            );
          } catch (_) {
            _user = null;
          }
        }
        notifyListeners();
        try {
          _user = await _service.me(token);
          await prefs.setString(_userKey, jsonEncode(_user!.toJson()));
        } on ApiException catch (error) {
          if (error.statusCode == 401) {
            _accessToken = null;
            _user = null;
            await prefs.remove(_tokenKey);
            await prefs.remove(_userKey);
          }
          // On a transient network failure, keep the cached profile so the
          // app can still show the signed-in state when connectivity returns.
        }
      }
    } catch (_) {
      _accessToken = null;
      _user = null;
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  Future<void> signIn({required String email, required String password}) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _service.signIn(email: email, password: password);
      await _saveSession(result);
    } catch (error) {
      _error = error is ApiException
          ? error.message
          : 'Unable to sign in. Please try again.';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> signUp({
    required String fullName,
    required String phone,
    required String country,
    required String career,
    required String email,
    required String password,
  }) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final result = await _service.signUp(
        fullName: fullName,
        phone: phone,
        country: country,
        career: career,
        email: email,
        password: password,
      );
      await _saveSession(result);
    } catch (error) {
      _error = error is ApiException
          ? error.message
          : 'Unable to create an account. Please try again.';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> resetPassword(
    String email,
    String oldPassword,
    String newPassword,
  ) => _service.resetPassword(email, oldPassword, newPassword);

  Future<void> signOut() async {
    final token = _accessToken;
    _accessToken = null;
    _user = null;
    _error = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
    } catch (_) {
      // Local state is already cleared; storage failure should not trap the user.
    }
    if (token != null) {
      try {
        await _service.logout(token);
      } on ApiException catch (e) {
        if (e.statusCode != 401 && !isAuthenticated) {
          _error =
              'Signed out locally. Server sign-out could not be confirmed.';
          notifyListeners();
        }
      }
    }
  }

  /// Phase 10 — apply a saved profile to the in-memory and persisted user.
  Future<void> applyProfile(User user) async {
    _user = user;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, jsonEncode(user.toJson()));
    } catch (_) {
      // Cache failure must not undo a successful server-side change.
    }
  }

  Future<void> _saveSession(AuthResult result) async {
    _accessToken = result.accessToken;
    _user = result.user;
    _error = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, result.accessToken);
    await prefs.setString(_userKey, jsonEncode(result.user.toJson()));
    notifyListeners();
  }
}

class AuthScope extends InheritedNotifier<AuthController> {
  const AuthScope({
    super.key,
    required AuthController controller,
    required super.child,
  }) : super(notifier: controller);

  static AuthController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AuthScope>();
    final controller = scope?.notifier;
    if (controller == null) {
      throw StateError('AuthScope not found. Wrap the app in AuthScope.');
    }
    return controller;
  }
}
