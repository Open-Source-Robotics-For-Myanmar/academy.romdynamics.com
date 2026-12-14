// Models shared by the catalogue and authentication services.

class Course {
  const Course({
    required this.slug,
    required this.title,
    required this.category,
    required this.duration,
    required this.summary,
    required this.availability,
    required this.modules,
    required this.fees,
  });

  final String slug;
  final String title;
  final String category;
  final String duration;
  final String summary;
  final String availability;
  final List<String> modules;
  final List<CourseFee> fees;

  factory Course.fromJson(Map<String, dynamic> json) {
    final rawModules = json['modules'];
    final modules = <String>[];
    if (rawModules is List) {
      for (final item in rawModules) {
        if (item is String) {
          if (item.trim().isNotEmpty) modules.add(item.trim());
        } else if (item is Map) {
          final map = Map<String, dynamic>.from(item);
          final name = map['name'] ?? map['module_name'] ?? map['title'];
          if (name is String && name.trim().isNotEmpty) {
            modules.add(name.trim());
          }
        }
      }
    }

    final rawFees = json['fees'];
    final fees = <CourseFee>[];
    if (rawFees is List) {
      for (final item in rawFees) {
        if (item is Map) {
          fees.add(CourseFee.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    return Course(
      slug: json['slug']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled course',
      category: json['category']?.toString() ?? 'Course',
      duration: json['duration']?.toString() ?? 'Flexible',
      summary: json['summary']?.toString() ?? '',
      availability: json['availability']?.toString() ?? 'contact_to_confirm',
      modules: modules,
      fees: fees,
    );
  }

  bool get isClosed => const {
    'temporarily_closed',
    'coming_soon',
    'not_opening',
  }.contains(availability);

  CourseFee? get lowestFee {
    if (fees.isEmpty) return null;
    return fees.reduce((a, b) => a.amount <= b.amount ? a : b);
  }

  String get availabilityLabel {
    if (availability == 'coming_soon') return 'Coming soon';
    if (availability == 'not_opening') return 'Not currently offered';
    if (isClosed) return 'Temporarily closed';
    if (availability == 'contact_to_confirm') return 'Contact to confirm';
    return 'Open';
  }
}

class CourseFee {
  const CourseFee({
    required this.mode,
    required this.amount,
    required this.basis,
  });

  final String mode;
  final int amount;
  final String basis;

  factory CourseFee.fromJson(Map<String, dynamic> json) {
    return CourseFee(
      mode: json['mode']?.toString() ?? 'Course fee',
      amount: int.tryParse(json['amount']?.toString() ?? '') ?? 0,
      basis: json['basis']?.toString() ?? '',
    );
  }
}

class User {
  const User({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    this.createdAt,
  });

  final int id;
  final String fullName;
  final String email;
  final String role;
  final bool isActive;
  final String? createdAt;

  factory User.fromJson(Map<String, dynamic> json) {
    final idRaw = json['id'] ?? json['user_id'];
    final activeRaw = json['isActive'] ?? json['is_active'];
    return User(
      id: int.tryParse(idRaw?.toString() ?? '') ?? 0,
      fullName:
          json['fullName']?.toString() ??
          json['full_name']?.toString() ??
          'Student',
      email: json['email']?.toString() ?? '',
      role: json['role']?.toString() ?? 'STUDENT',
      isActive: activeRaw is bool
          ? activeRaw
          : activeRaw?.toString().toLowerCase() == 'true',
      createdAt: (json['createdAt'] ?? json['created_at'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'fullName': fullName,
    'email': email,
    'role': role,
    'isActive': isActive,
    'createdAt': createdAt,
  };

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return email.isEmpty ? 'RD' : email.substring(0, 1).toUpperCase();
    }
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }
}

class AuthResult {
  const AuthResult({required this.accessToken, required this.user});

  final String accessToken;
  final User user;
}
