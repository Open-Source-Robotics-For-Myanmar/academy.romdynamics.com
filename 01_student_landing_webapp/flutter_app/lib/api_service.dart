/** HTTP clients for the catalogue and authentication APIs. */

import 'dart:convert';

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
  if (response.statusCode == 401) return 'Your session is invalid or has expired. Please sign in again.';
  if (response.statusCode == 409) return 'An account with this email already exists.';
  if (response.statusCode == 429) return 'Too many attempts. Please wait a moment and try again.';
  return 'Request failed (${response.statusCode}). Please try again.';
}

class AuthService {
  Future<AuthResult> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final response = await http.post(
      _apiUri('/api/auth/signup'),
      headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({
        'full_name': fullName,
        'email': email,
        'password': password,
      }),
    );
    if (response.statusCode != 201 && response.statusCode != 200) {
      throw ApiException(_errorMessage(response), statusCode: response.statusCode);
    }
    final data = _decodeObject(response);
    final token = data['access_token']?.toString();
    final user = data['user'];
    if (token == null || token.isEmpty || user is! Map) {
      throw const ApiException('The server did not return a complete sign-in response.', statusCode: 502);
    }
    return AuthResult(accessToken: token, user: User.fromJson(Map<String, dynamic>.from(user)));
  }

  Future<AuthResult> signIn({required String email, required String password}) async {
    final response = await http.post(
      _apiUri('/api/auth/signin'),
      headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (response.statusCode != 200) {
      throw ApiException(_errorMessage(response), statusCode: response.statusCode);
    }
    final data = _decodeObject(response);
    final token = data['access_token']?.toString();
    final user = data['user'];
    if (token == null || token.isEmpty || user is! Map) {
      throw const ApiException('The server did not return a complete sign-in response.', statusCode: 502);
    }
    return AuthResult(accessToken: token, user: User.fromJson(Map<String, dynamic>.from(user)));
  }

  Future<User> me(String accessToken) async {
    final response = await http.get(
      _apiUri('/api/auth/me'),
      headers: {'Authorization': 'Bearer $accessToken', 'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw ApiException(_errorMessage(response), statusCode: response.statusCode);
    }
    final data = _decodeObject(response);
    if (data.isEmpty) throw const ApiException('The server returned an empty profile.', statusCode: 502);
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
      throw ApiException(_errorMessage(response), statusCode: response.statusCode);
    }
    if (response.body.isEmpty) throw const ApiException('The course catalogue was empty.', statusCode: 502);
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
      throw ApiException('The course catalogue could not be read.', statusCode: 502);
    }
  }
}
