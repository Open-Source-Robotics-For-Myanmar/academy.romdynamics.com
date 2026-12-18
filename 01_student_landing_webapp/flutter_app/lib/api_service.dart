/** HTTP clients for the catalogue and authentication APIs. */

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

const String _apiBase = String.fromEnvironment('API_BASE', defaultValue: '');

Uri _apiUri(String path) {
  final base = _apiBase.isEmpty ? '' : _apiBase.replaceAll(RegExp(r'/+$'), '');
  return Uri.parse(base.isEmpty ? path : '$base$path');
}

Map<String, dynamic> _decodeObject(http.Response response) {
  if (response.body.isEmpty) return const {};
  try {
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return const {};
  } catch (_) {
    return const {};
  }
}

String _errorMessage(http.Response response) {
  final data = _decodeObject(response);
  final detail = data['detail'];
  if (detail is String && detail.trim().isNotEmpty) return detail;
  if (detail is List) {
    for (final item in detail) {
      if (item is Map && item['msg'] is String) return item['msg'].toString();
      if (item is String && item.trim().isNotEmpty) return item;
    }
  }
  final message = data['message'];
  if (message is String && message.trim().isNotEmpty) return message;
  if (response.statusCode == 401) {
    return 'Your session is invalid or has expired. Please sign in again.';
  }
  if (response.statusCode == 409) {
    return 'An account with this email already exists.';
  }
  if (response.statusCode == 429) {
    return 'Too many attempts. Please wait a moment and try again.';
  }
  return 'Request failed (${response.statusCode}). Please try again.';
}

class AuthService {
  Future<void> logout(String token) async {
    await PortalApi(token).request('/auth/logout', body: {});
  }

  Future<void> resetPassword(
    String email,
    String oldPassword,
    String newPassword,
  ) async {
    await PortalApi('').request(
      '/auth/reset-password',
      body: {
        'email': email.trim(),
        'password': oldPassword,
        'new_password': newPassword,
      },
    );
  }

  Future<AuthResult> signUp({
    required String fullName,
    required String phone,
    required String country,
    required String career,
    required String email,
    required String password,
  }) async {
    final response = await http.post(
      _apiUri('/api/auth/signup'),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({
        'full_name': fullName,
        'phone_number': phone,
        'country': country,
        'education_or_career': career,
        'email': email,
        'password': password,
      }),
    );
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw ApiException(
        _errorMessage(response),
        statusCode: response.statusCode,
      );
    }
    final data = _decodeObject(response);
    final token = data['access_token']?.toString();
    final user = data['user'];
    if (token == null || token.isEmpty || user is! Map) {
      throw const ApiException(
        'The server did not return a complete sign-in response.',
        statusCode: 502,
      );
    }
    return AuthResult(
      accessToken: token,
      user: User.fromJson(Map<String, dynamic>.from(user)),
    );
  }

  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    final response = await http.post(
      _apiUri('/api/auth/signin'),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (response.statusCode != 200) {
      throw ApiException(
        _errorMessage(response),
        statusCode: response.statusCode,
      );
    }
    final data = _decodeObject(response);
    final token = data['access_token']?.toString();
    final user = data['user'];
    if (token == null || token.isEmpty || user is! Map) {
      throw const ApiException(
        'The server did not return a complete sign-in response.',
        statusCode: 502,
      );
    }
    return AuthResult(
      accessToken: token,
      user: User.fromJson(Map<String, dynamic>.from(user)),
    );
  }

  Future<User> me(String accessToken) async {
    final response = await http.get(
      _apiUri('/api/auth/me'),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Accept': 'application/json',
      },
    );
    if (response.statusCode != 200) {
      throw ApiException(
        _errorMessage(response),
        statusCode: response.statusCode,
      );
    }
    final data = _decodeObject(response);
    if (data.isEmpty) {
      throw const ApiException(
        'The server returned an empty profile.',
        statusCode: 502,
      );
    }
    return User.fromJson(data);
  }
}

class CourseService {
  Future<List<Course>> fetchCourses() async {
    final response = await http.get(
      _apiUri('/api/courses/'),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw ApiException(
        _errorMessage(response),
        statusCode: response.statusCode,
      );
    }
    if (response.body.isEmpty) {
      throw const ApiException(
        'The course catalogue was empty.',
        statusCode: 502,
      );
    }
    try {
      final decoded = jsonDecode(response.body);
      final rawItems = decoded is Map && decoded['items'] is List
          ? decoded['items'] as List
          : decoded is List
          ? decoded
          : const <dynamic>[];
      return rawItems
          .whereType<Map>()
          .map((item) => Course.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (formatError) {
      throw ApiException(
        'The course catalogue could not be read.',
        statusCode: 502,
      );
    }
  }
}

class PortalApi {
  const PortalApi(this.token);
  final String token;

  Future<http.Response> _send(
    String path,
    String method,
    Map<String, dynamic>? body,
  ) async {
    final req = http.Request(method, _apiUri('/api$path'));
    if (token.isNotEmpty) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    try {
      final res = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 30)),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException(_errorMessage(res), statusCode: res.statusCode);
      }
      return res;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(
        'Connection interrupted. Check your connection and try again.',
      );
    }
  }

  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, dynamic>? body,
    String? method,
  }) async {
    final res = await _send(
      path,
      method ?? (body == null ? 'GET' : 'POST'),
      body,
    );
    return _decodeObject(res);
  }

  Future<Uint8List> image(String path) async =>
      (await _send(path, 'GET', null)).bodyBytes;
}

/// Phase 10 — self-service profile endpoints.
extension ProfileApi on PortalApi {
  Future<User> fetchProfile() async {
    final data = await request('/auth/profile');
    return User.fromJson(data);
  }

  Future<List<ProfileChange>> fetchProfileChanges() async {
    final data = await request('/auth/profile/changes');
    final items = data['items'];
    if (items is! List) return const <ProfileChange>[];
    return items
        .whereType<Map>()
        .map((item) => ProfileChange.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<User> updateProfile(Map<String, dynamic> body) async {
    final data = await request('/auth/profile', method: 'PUT', body: body);
    return User.fromJson(data);
  }

  Future<void> closeAccount(String password) async {
    await request(
      '/auth/account',
      method: 'DELETE',
      body: <String, dynamic>{'password': password},
    );
  }
}
