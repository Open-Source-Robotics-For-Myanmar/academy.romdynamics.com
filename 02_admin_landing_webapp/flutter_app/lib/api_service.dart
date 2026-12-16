import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);

  @override
  String toString() => message;
}

/// Talks to the admin gateway with a relative base by default, so the same
/// build works behind nginx on any host. Pass --dart-define=ADMIN_API_BASE=...
/// to point at a different origin during development.
class AdminApiService {
  final SharedPreferences prefs;
  final String base;

  AdminApiService({required this.prefs, String? base})
      : base = base ?? const String.fromEnvironment('ADMIN_API_BASE', defaultValue: '');

  static const _tokenKey = 'admin_token';
  static const _timeout = Duration(seconds: 12);

  String get token => prefs.getString(_tokenKey) ?? '';
  bool get isSignedIn => token.isNotEmpty;

  Future<void> _saveToken(String value) => prefs.setString(_tokenKey, value);
  Future<void> clearToken() => prefs.remove(_tokenKey);

  Uri _uri(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('$base$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  Map<String, String> _headers({bool auth = true}) => <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (auth && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  dynamic _decode(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return <dynamic, dynamic>{};
      try {
        return jsonDecode(response.body);
      } catch (_) {
        return response.body;
      }
    }
    var detail = 'Request failed (${response.statusCode}).';
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['detail'] != null) {
        detail = body['detail'].toString();
      }
    } catch (_) {
      // Keep the status-code fallback.
    }
    throw ApiException(detail);
  }

  Future<dynamic> _get(String path, {bool auth = true, Map<String, String>? query}) async {
    try {
      final response = await http
          .get(_uri(path, query), headers: _headers(auth: auth))
          .timeout(_timeout);
      return _decode(response);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('Cannot reach the admin API.');
    }
  }

  Future<dynamic> _write(String method, String path, Object body,
      {bool auth = true}) async {
    final uri = _uri(path);
    final headers = _headers(auth: auth);
    final payload = jsonEncode(body);
    try {
      final http.Response response;
      switch (method) {
        case 'POST':
          response = await http.post(uri, headers: headers, body: payload).timeout(_timeout);
        case 'PUT':
          response = await http.put(uri, headers: headers, body: payload).timeout(_timeout);
        case 'PATCH':
          response = await http.patch(uri, headers: headers, body: payload).timeout(_timeout);
        default:
          throw ApiException('Unsupported method: $method');
      }
      return _decode(response);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('Cannot reach the admin API.');
    }
  }

  Future<void> signIn(String username, String password) async {
    final data = await _write(
      'POST',
      '/api/admin/auth/signin',
      <String, String>{'username': username, 'password': password},
      auth: false,
    );
    final token = data is Map
        ? (data['token'] ?? data['access_token'])?.toString()
        : null;
    if (token == null || token.isEmpty) {
      throw const ApiException('Sign-in response did not include a token.');
    }
    await _saveToken(token);
  }

  Future<void> signOut() => clearToken();

  Future<AdminSummary> summary() async =>
      AdminSummary.fromJson(await _get('/api/admin/summary'));

  Future<List<AdminUser>> users({String query = '', String status = 'all'}) async {
    final data = await _get('/api/admin/users',
        query: <String, String>{'q': query, 'status': status});
    return adminUsersFromJson(data);
  }

  Future<void> setUserLocked(String id, bool locked) async {
    await _write('POST', '/api/admin/users/$id/lock',
        <String, bool>{'locked': locked});
  }

  Future<void> setUserApproved(String id, bool approved) async {
    await _write('POST', '/api/admin/users/$id/approve',
        <String, bool>{'approved': approved});
  }

  Future<List<PaymentRecord>> payments() async =>
      paymentsFromJson(await _get('/api/admin/payments'));

  Future<void> reviewPayment(String id, String decision) async {
    await _write('POST', '/api/admin/payments/$id/review',
        <String, String>{'decision': decision});
  }

  /// The rate service already exists; GET is public.
  Future<RateInfo> rate() async =>
      RateInfo.fromJson(await _get('/api/pcd/rate', auth: false));

  /// Pending the dedicated admin auth backend (11_admin_authentication).
  Future<void> setRate(double mmkPerPcd) async {
    await _write('PUT', '/api/admin/pcd/rate',
        <String, double>{'mmk_per_pcd': mmkPerPcd});
  }

  Future<TelegramStatus> telegramStatus() async =>
      TelegramStatus.fromJson(await _get('/api/admin/telegram/status'));

  Future<List<BackupFile>> backups() async =>
      backupsFromJson(await _get('/api/admin/backups'));

  Future<BackupFile> createBackup(String database) async =>
      BackupFile.fromJson(await _write(
        'POST',
        '/api/admin/backups',
        <String, String>{'database': database},
      ));

  Future<void> restoreBackup(String name, String database) async {
    await _write(
      'POST',
      '/api/admin/backups/$name/restore',
      <String, dynamic>{'database': database, 'confirm': true},
    );
  }
}
