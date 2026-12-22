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

/// A binary response that the browser will save as a file.
class JsonDownload {
  final String name;
  final List<int> bytes;

  const JsonDownload({required this.name, required this.bytes});
}

/// Talks to the admin gateway with a relative base by default, so the same
/// build works behind nginx on any host. Pass --dart-define=ADMIN_API_BASE=...
/// to point at a different origin during development.
class AdminApiService {
  final SharedPreferences prefs;
  final String base;

  AdminApiService({required this.prefs, String? base})
    : base =
          base ??
          const String.fromEnvironment('ADMIN_API_BASE', defaultValue: '');

  static const _tokenKey = 'admin_token';
  static const _timeout = Duration(seconds: 12);
  // JSON export/import can take well over a minute on a large database.
  static const _downloadTimeout = Duration(seconds: 180);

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

  Future<dynamic> _get(
    String path, {
    bool auth = true,
    Map<String, String>? query,
  }) async {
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

  String _attachmentName(http.Response response) {
    final value = response.headers['content-disposition'] ?? '';
    final match = RegExp(r'filename="?([^";]+)"?').firstMatch(value);
    final name = match?.group(1)?.trim() ?? '';
    return name.isEmpty ? 'backup.json' : name;
  }

  /// GET a binary .json response without going through the JSON decoder.
  Future<JsonDownload> downloadJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    try {
      final response = await http
          .get(_uri(path, query), headers: headers)
          .timeout(_downloadTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        var detail = 'Download failed (${response.statusCode}).';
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
      return JsonDownload(
        name: _attachmentName(response),
        bytes: response.bodyBytes,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException('Cannot reach the admin API.');
    }
  }

  Future<dynamic> _write(
    String method,
    String path,
    Object body, {
    bool auth = true,
  }) async {
    final uri = _uri(path);
    final headers = _headers(auth: auth);
    final payload = jsonEncode(body);
    try {
      final http.Response response;
      switch (method) {
        case 'POST':
          response = await http
              .post(uri, headers: headers, body: payload)
              .timeout(_timeout);
        case 'PUT':
          response = await http
              .put(uri, headers: headers, body: payload)
              .timeout(_timeout);
        case 'PATCH':
          response = await http
              .patch(uri, headers: headers, body: payload)
              .timeout(_timeout);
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

  Future<List<AdminUser>> users({
    String query = '',
    String status = 'all',
  }) async {
    final data = await _get(
      '/api/admin/users',
      query: <String, String>{'q': query, 'status': status},
    );
    return adminUsersFromJson(data);
  }

  Future<UserDetail> userDetail(String id) async =>
      UserDetail.fromJson(await _get('/api/admin/users/$id'));

  Future<void> setUserLocked(String id, bool locked) async {
    await _write('POST', '/api/admin/users/$id/lock', <String, bool>{
      'locked': locked,
    });
  }

  Future<void> setUserApproved(String id, bool approved) async {
    await _write('POST', '/api/admin/users/$id/approve', <String, bool>{
      'approved': approved,
    });
  }

  Future<List<PaymentRecord>> payments() async =>
      paymentsFromJson(await _get('/api/admin/payments'));

  Future<void> reviewPayment(String id, String decision) async {
    await _write('POST', '/api/admin/payments/$id/review', <String, String>{
      'decision': decision,
    });
  }

  /// The rate service already exists; GET is public.
  Future<RateInfo> rate() async =>
      RateInfo.fromJson(await _get('/api/pcd/rate', auth: false));

  /// The gateway already routes /api/pcd/ to the rate service; its PUT accepts
  /// the dedicated admin token through portal.admin's dual auth check.
  Future<void> setRate(double mmkPerPcd) async {
    await _write('PUT', '/api/pcd/rate', <String, double>{
      'mmk_per_pcd': mmkPerPcd,
    });
  }

  Future<TelegramStatus> telegramStatus() async =>
      TelegramStatus.fromJson(await _get('/api/admin/telegram/status'));

  Future<EmailSettings> emailSettings() async =>
      EmailSettings.fromJson(await _get('/api/admin/email/settings'));

  Future<EmailSettings> saveEmailSettings({
    required String host,
    required int port,
    required String security,
    required String username,
    required String password,
    required String fromEmail,
    required String fromName,
    required String replyTo,
    required int timeoutSeconds,
  }) async {
    final data = await _write(
      'PUT',
      '/api/admin/email/settings',
      <String, dynamic>{
        'host': host,
        'port': port,
        'security': security,
        'username': username,
        if (password.isNotEmpty) 'password': password,
        'from_email': fromEmail,
        'from_name': fromName,
        'reply_to': replyTo,
        'timeout_seconds': timeoutSeconds,
      },
    );
    return EmailSettings.fromJson(data);
  }

  Future<Map<String, dynamic>> sendEmail({
    required String to,
    required String subject,
    required String message,
  }) async {
    final data = await _write(
      'POST',
      '/api/admin/email/send',
      <String, String>{
        'to': to,
        'subject': subject,
        'message': message,
      },
    );
    return data is Map
        ? Map<String, dynamic>.from(data)
        : <String, dynamic>{'ok': true};
  }

  Future<List<AdminCourse>> courses() async =>
      adminCoursesFromJson(await _get('/api/admin/courses'));

  Future<String> courseTemplate(String courseType) async {
    final response = await _get(
      '/api/admin/courses/template',
      query: <String, String>{'course_type': courseType},
    );
    if (response is Map && response['markdown'] is String) {
      return response['markdown'] as String;
    }
    throw const ApiException('The course template is unavailable.');
  }

  Future<String> courseMarkdown(String slug) async {
    final response = await _get(
      '/api/admin/courses/${Uri.encodeComponent(slug)}/markdown',
    );
    if (response is Map && response['markdown'] is String) {
      return response['markdown'] as String;
    }
    throw const ApiException('The course Markdown file is unavailable.');
  }

  Future<Map<String, dynamic>> createCourseMarkdown(
    String courseType,
    String markdown,
  ) async {
    final response = await _write(
      'POST',
      '/api/admin/courses',
      <String, String>{'course_type': courseType, 'markdown': markdown},
    );
    return response is Map
        ? Map<String, dynamic>.from(response)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> updateCourseMarkdown(
    String slug,
    String markdown,
  ) async {
    final response = await _write(
      'PUT',
      '/api/admin/courses/${Uri.encodeComponent(slug)}/markdown',
      <String, String>{'markdown': markdown},
    );
    return response is Map
        ? Map<String, dynamic>.from(response)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> courseOutline(String slug) async {
    final data = await _get(
      '/api/admin/courses/${Uri.encodeComponent(slug)}/outline',
    );
    final map = data is Map
        ? Map<String, dynamic>.from(data)
        : <String, dynamic>{};
    final outline = map['outline'];
    if (outline is Map) return Map<String, dynamic>.from(outline);
    return <String, dynamic>{'total_videos': 0, 'sections': <dynamic>[]};
  }

  Future<void> saveCourseOutline(
    String slug,
    Map<String, dynamic> outline,
  ) async {
    await _write(
      'PUT',
      '/api/admin/courses/${Uri.encodeComponent(slug)}/outline',
      <String, dynamic>{'outline': outline},
    );
  }

  Future<List<BackupFile>> backups() async =>
      backupsFromJson(await _get('/api/admin/backups'));

  /// `all` creates both dumps; every selection returns a list of files.
  Future<List<BackupFile>> createBackups(String database) async =>
      backupsFromJson(
        await _write('POST', '/api/admin/backups', <String, String>{
          'database': database,
        }),
      );

  /// Fresh plain-SQL export. `all` returns one file with both databases.
  Future<JsonDownload> exportJson(String database) => downloadJson(
    '/api/admin/backups/export',
    query: <String, String>{'database': database},
  );

  /// Convert one stored JSON backup to a downloadable .json file.
  Future<JsonDownload> downloadBackupJson(String name) =>
      downloadJson('/api/admin/backups/${Uri.encodeComponent(name)}/json');

  Future<void> restoreBackup(String name, String database) async {
    await _write('POST', '/api/admin/backups/$name/restore', <String, dynamic>{
      'database': database,
      'confirm': true,
    });
  }
}
