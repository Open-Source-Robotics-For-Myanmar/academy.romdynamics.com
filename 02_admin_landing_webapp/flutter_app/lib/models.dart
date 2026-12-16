String _text(dynamic value) => value?.toString() ?? '';

int _number(dynamic value) =>
    value is int ? value : int.tryParse(_text(value)) ?? 0;

double _decimal(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse(_text(value)) ?? 0;

bool _flag(dynamic value) =>
    value is bool ? value : _text(value).toLowerCase() == 'true';

class AdminSummary {
  final int users;
  final int activeUsers;
  final int lockedUsers;
  final int pendingPayments;
  final int approvedPayments;

  const AdminSummary({
    this.users = 0,
    this.activeUsers = 0,
    this.lockedUsers = 0,
    this.pendingPayments = 0,
    this.approvedPayments = 0,
  });

  factory AdminSummary.fromJson(dynamic json) {
    if (json is! Map) return const AdminSummary();
    return AdminSummary(
      users: _number(json['users'] ?? json['total_users']),
      activeUsers: _number(json['active_users']),
      lockedUsers: _number(json['locked_users']),
      pendingPayments: _number(json['pending_payments']),
      approvedPayments: _number(json['approved_payments']),
    );
  }
}

class AdminUser {
  final String id;
  final String email;
  final String role;
  final bool locked;
  final bool approved;
  final DateTime? lastSignIn;

  const AdminUser({
    required this.id,
    required this.email,
    required this.role,
    required this.locked,
    required this.approved,
    this.lastSignIn,
  });

  factory AdminUser.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return AdminUser(
      id: _text(map['id']),
      email: _text(map['email']),
      role: _text(map['role']).isEmpty ? 'STUDENT' : _text(map['role']),
      locked: _flag(map['locked'] ?? map['is_locked']),
      approved: _flag(map['approved'] ?? map['is_approved']),
      lastSignIn: DateTime.tryParse(_text(map['last_sign_in_at'])),
    );
  }
}

class PaymentRecord {
  final String id;
  final String user;
  final String amount;
  final String status;
  final String submittedAt;

  const PaymentRecord({
    required this.id,
    required this.user,
    required this.amount,
    required this.status,
    required this.submittedAt,
  });

  factory PaymentRecord.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return PaymentRecord(
      id: _text(map['id']),
      user: _text(map['email'] ?? map['user_email'] ?? map['user_id']),
      amount: _text(map['amount_mmk'] ?? map['amount']),
      status: _text(map['status']).isEmpty ? 'PENDING' : _text(map['status']),
      submittedAt: _text(map['submitted_at'] ?? map['created_at']),
    );
  }
}

class RateInfo {
  final String currency;
  final String symbol;
  final double mmkPerPcd;
  final String createdAt;

  const RateInfo({
    required this.currency,
    required this.symbol,
    required this.mmkPerPcd,
    required this.createdAt,
  });

  factory RateInfo.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    final rate = map['rate'] is Map ? map['rate'] as Map : map;
    return RateInfo(
      currency: _text(map['currency']).isEmpty
          ? 'Premium Credit Dingar'
          : _text(map['currency']),
      symbol: _text(map['symbol']).isEmpty ? 'PCD' : _text(map['symbol']),
      mmkPerPcd: _decimal(rate['mmk_per_pcd']),
      createdAt: _text(rate['created_at']),
    );
  }
}

class TelegramStatus {
  final bool configured;
  final bool reviews;
  final String groupChatId;
  final List<String> adminChatIds;

  const TelegramStatus({
    required this.configured,
    required this.reviews,
    required this.groupChatId,
    required this.adminChatIds,
  });

  factory TelegramStatus.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    final rawIds = map['admin_chat_ids'];
    return TelegramStatus(
      configured: _flag(map['configured']),
      reviews: _flag(map['reviews']),
      groupChatId: _text(map['group_chat_id']),
      adminChatIds: rawIds is List
          ? rawIds.map((v) => _text(v)).where((v) => v.isNotEmpty).toList()
          : <String>[],
    );
  }
}

List<T> _rows<T>(dynamic data, T Function(dynamic) build) {
  final source = data is Map ? data['items'] ?? data['users'] ?? data['payments'] : data;
  if (source is! List) return <T>[];
  return source.map((item) => build(item)).toList();
}

class AdminCourse {
  final String slug;
  final String courseId;
  final String title;
  final int totalVideos;
  final int sections;

  const AdminCourse({
    required this.slug,
    required this.courseId,
    required this.title,
    required this.totalVideos,
    required this.sections,
  });

  factory AdminCourse.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return AdminCourse(
      slug: _text(map['slug']),
      courseId: _text(map['course_id']),
      title: _text(map['title']),
      totalVideos: _number(map['total_videos']),
      sections: _number(map['sections']),
    );
  }
}

List<AdminCourse> adminCoursesFromJson(dynamic data) =>
    _rows(data, (item) => AdminCourse.fromJson(item));

class BackupFile {
  final String name;
  final String database;
  final int size;
  final String modified;

  const BackupFile({
    required this.name,
    required this.database,
    required this.size,
    required this.modified,
  });

  factory BackupFile.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return BackupFile(
      name: _text(map['name']),
      database: _text(map['database']).isEmpty
          ? _text(map['name']).split('-').first
          : _text(map['database']),
      size: _number(map['size']),
      modified: _text(map['modified']),
    );
  }
}

List<BackupFile> backupsFromJson(dynamic data) =>
    _rows(data, (item) => BackupFile.fromJson(item));

List<AdminUser> adminUsersFromJson(dynamic data) =>
    _rows(data, (item) => AdminUser.fromJson(item));

List<PaymentRecord> paymentsFromJson(dynamic data) =>
    _rows(data, (item) => PaymentRecord.fromJson(item));
