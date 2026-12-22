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
  final int activeSessions;

  const AdminSummary({
    this.users = 0,
    this.activeUsers = 0,
    this.lockedUsers = 0,
    this.pendingPayments = 0,
    this.approvedPayments = 0,
    this.activeSessions = 0,
  });

  factory AdminSummary.fromJson(dynamic json) {
    if (json is! Map) return const AdminSummary();
    return AdminSummary(
      users: _number(json['users'] ?? json['total_users']),
      activeUsers: _number(json['activeUsers'] ?? json['active_users']),
      lockedUsers: _number(json['lockedUsers'] ?? json['locked_users']),
      pendingPayments: _number(
        json['pendingPayments'] ?? json['pending_payments'],
      ),
      approvedPayments: _number(
        json['approvedPayments'] ?? json['approved_payments'],
      ),
      activeSessions: _number(
        json['activeSessions'] ?? json['active_sessions'],
      ),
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
  final String course;

  const PaymentRecord({
    required this.id,
    required this.user,
    required this.amount,
    required this.status,
    required this.submittedAt,
    this.course = '',
  });

  factory PaymentRecord.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return PaymentRecord(
      id: _text(map['id']),
      course: _text(map['course'] ?? map['course_title']),
      user: _text(
        map['user'] ?? map['email'] ?? map['user_email'] ?? map['user_id'],
      ),
      amount: _text(map['amount_mmk'] ?? map['amount']),
      status: _text(map['status']).isEmpty ? 'PENDING' : _text(map['status']),
      submittedAt: _text(
        map['submittedAt'] ?? map['submitted_at'] ?? map['created_at'],
      ),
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

class EmailSettings {
  final bool configured;
  final String host;
  final int port;
  final String security;
  final String username;
  final bool passwordSet;
  final String fromEmail;
  final String fromName;
  final String replyTo;
  final int timeoutSeconds;
  final String? updatedAt;

  const EmailSettings({
    required this.configured,
    required this.host,
    required this.port,
    required this.security,
    required this.username,
    required this.passwordSet,
    required this.fromEmail,
    required this.fromName,
    required this.replyTo,
    required this.timeoutSeconds,
    this.updatedAt,
  });

  factory EmailSettings.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return EmailSettings(
      configured: _flag(map['configured']),
      host: _text(map['host']),
      port: map['port'] is num
          ? (map['port'] as num).toInt()
          : int.tryParse(_text(map['port'])) ?? 587,
      security: _text(map['security']).isEmpty
          ? 'starttls'
          : _text(map['security']),
      username: _text(map['username']),
      passwordSet: _flag(map['password_set']),
      fromEmail: _text(map['from_email']),
      fromName: _text(map['from_name']),
      replyTo: _text(map['reply_to']),
      timeoutSeconds: map['timeout_seconds'] is num
          ? (map['timeout_seconds'] as num).toInt()
          : int.tryParse(_text(map['timeout_seconds'])) ?? 15,
      updatedAt: map['updated_at']?.toString(),
    );
  }
}

List<T> _rows<T>(dynamic data, T Function(dynamic) build) {
  final source = data is Map
      ? data['items'] ?? data['users'] ?? data['payments']
      : data;
  if (source is! List) return <T>[];
  return source.map((item) => build(item)).toList();
}

class AdminCourse {
  final String slug;
  final String courseId;
  final String title;
  final String courseType;
  final int totalVideos;
  final int sections;

  const AdminCourse({
    required this.slug,
    required this.courseId,
    required this.title,
    required this.courseType,
    required this.totalVideos,
    required this.sections,
  });

  factory AdminCourse.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return AdminCourse(
      slug: _text(map['slug']),
      courseId: _text(map['course_id']),
      title: _text(map['title']),
      courseType: _text(map['course_type']),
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

class UserCourse {
  const UserCourse({
    required this.title,
    required this.slug,
    required this.status,
    required this.amountMmk,
    required this.pcd,
    required this.transactionId,
    required this.submittedAt,
  });

  final String title;
  final String slug;
  final String status;
  final int amountMmk;
  final double pcd;
  final String? transactionId;
  final String? submittedAt;

  factory UserCourse.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    return UserCourse(
      title: _text(map['title']),
      slug: _text(map['slug']),
      status: _text(map['status']),
      amountMmk: _number(map['amountMmk']),
      pcd: _decimal(map['pcd']),
      transactionId: map['transactionId']?.toString(),
      submittedAt: map['submittedAt']?.toString(),
    );
  }
}

class UserEvent {
  const UserEvent({
    required this.label,
    required this.detail,
    required this.at,
  });

  final String label;
  final String detail;
  final String? at;

  factory UserEvent.fromJson(dynamic json, {required bool change}) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    if (change) {
      return UserEvent(
        label: _text(map['field']),
        detail:
            '${map['oldValue'] ?? '—'} → ${map['newValue'] ?? '—'} · ${_text(map['changedBy'])}',
        at: map['at']?.toString(),
      );
    }
    return UserEvent(
      label: _text(map['event']),
      detail: map['reason'] == null ? _text(map['ip']) : _text(map['reason']),
      at: map['at']?.toString(),
    );
  }
}

class UserDetail {
  const UserDetail({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.locked,
    required this.approved,
    required this.phoneNumber,
    required this.country,
    required this.educationOrCareer,
    required this.icon,
    required this.createdAt,
    required this.activeSessions,
    required this.walletBalance,
    required this.walletCredits,
    required this.courses,
    required this.logins,
    required this.changes,
  });

  final String id;
  final String fullName;
  final String email;
  final String role;
  final bool locked;
  final bool approved;
  final String? phoneNumber;
  final String? country;
  final String? educationOrCareer;
  final String? icon;
  final String? createdAt;
  final int activeSessions;
  final double walletBalance;
  final int walletCredits;
  final List<UserCourse> courses;
  final List<UserEvent> logins;
  final List<UserEvent> changes;

  factory UserDetail.fromJson(dynamic json) {
    final map = json is Map ? json : <dynamic, dynamic>{};
    final wallet = map['wallet'] is Map
        ? map['wallet'] as Map
        : <dynamic, dynamic>{};
    final rawCourses = map['courses'];
    final rawLogins = map['logins'];
    final rawChanges = map['changes'];
    return UserDetail(
      id: _text(map['id']),
      fullName: _text(map['fullName']),
      email: _text(map['email']),
      role: _text(map['role']).isEmpty ? 'STUDENT' : _text(map['role']),
      locked: _flag(map['locked']),
      approved: _flag(map['approved']),
      phoneNumber: map['phoneNumber']?.toString(),
      country: map['country']?.toString(),
      educationOrCareer: map['educationOrCareer']?.toString(),
      icon: map['icon']?.toString(),
      createdAt: map['createdAt']?.toString(),
      activeSessions: _number(map['activeSessions']),
      walletBalance: _decimal(wallet['balance']),
      walletCredits: _number(wallet['credits']),
      courses: rawCourses is List
          ? rawCourses.map((v) => UserCourse.fromJson(v)).toList()
          : <UserCourse>[],
      logins: rawLogins is List
          ? rawLogins.map((v) => UserEvent.fromJson(v, change: false)).toList()
          : <UserEvent>[],
      changes: rawChanges is List
          ? rawChanges.map((v) => UserEvent.fromJson(v, change: true)).toList()
          : <UserEvent>[],
    );
  }
}
