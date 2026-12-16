import 'package:flutter/foundation.dart';

import 'api_service.dart';

class AuthController extends ChangeNotifier {
  final AdminApiService api;

  AuthController(this.api);

  String? error;
  bool busy = false;

  bool get signedIn => api.isSignedIn;

  Future<bool> signIn(String username, String password) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await api.signIn(username, password);
      return true;
    } on ApiException catch (e) {
      error = e.message;
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    await api.signOut();
    notifyListeners();
  }
}
