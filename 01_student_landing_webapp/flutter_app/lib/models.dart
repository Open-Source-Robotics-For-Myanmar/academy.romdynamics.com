// Models shared by the catalogue and authentication services.

/// One folder from the course-outline Markdown files. Video names are kept
/// verbatim; `type == 'module'` marks a diploma module heading.
class CourseOutlineNode {
  const CourseOutlineNode({
    required this.title,
    required this.type,
    required this.videos,
    required this.children,
  });

  final String title;
  final String type;
  final List<String> videos;
  final List<CourseOutlineNode> children;

  int get videoCount =>
      videos.length + children.fold(0, (sum, node) => sum + node.videoCount);

  factory CourseOutlineNode.fromJson(dynamic item) {
    final map = item is Map
        ? Map<String, dynamic>.from(item)
        : <dynamic, dynamic>{};
    final rawVideos = map['videos'];
    final videos = <String>[];
    if (rawVideos is List) {
      for (final video in rawVideos) {
        final name = video?.toString().trim() ?? '';
        if (name.isNotEmpty) videos.add(name);
      }
    }
    final rawChildren = map['children'];
    final children = <CourseOutlineNode>[];
    if (rawChildren is List) {
      for (final child in rawChildren) {
        if (child is Map) children.add(CourseOutlineNode.fromJson(child));
      }
    }
    return CourseOutlineNode(
      title: map['title']?.toString().trim() ?? '',
      type: map['type']?.toString() ?? '',
      videos: videos,
      children: children,
    );
  }
}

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
    this.outline = const <CourseOutlineNode>[],
  });

  final String slug;
  final String title;
  final String category;
  final String duration;
  final String summary;
  final String availability;
  final List<String> modules;
  final List<CourseFee> fees;
  final List<CourseOutlineNode> outline;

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

    final rawOutline = json['outline'];
    final outline = <CourseOutlineNode>[];
    if (rawOutline is Map && rawOutline['sections'] is List) {
      for (final item in rawOutline['sections'] as List) {
        if (item is Map) outline.add(CourseOutlineNode.fromJson(item));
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
      outline: outline,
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
    this.phoneNumber,
    this.country,
    this.educationOrCareer,
    this.icon,
    this.visibility = 'PRIVATE',
  });

  final int id;
  final String fullName;
  final String email;
  final String role;
  final bool isActive;
  final String? createdAt;
  final String? phoneNumber;
  final String? country;
  final String? educationOrCareer;
  final String? icon;
  final String visibility;

  static bool isEmailName(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(value);

  factory User.fromJson(Map<String, dynamic> json) {
    final idRaw = json['id'] ?? json['user_id'];
    final activeRaw = json['isActive'] ?? json['is_active'];
    final email = json['email']?.toString().trim() ?? '';
    // Older cached profiles sometimes stored an email as the display name.
    final name = [json['username'], json['fullName'], json['full_name']]
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty && !isEmailName(value))
        .firstOrNull;
    final localPart = email.split('@').first;
    return User(
      id: int.tryParse(idRaw?.toString() ?? '') ?? 0,
      fullName: name ?? (localPart.isEmpty ? 'Student' : localPart),
      email: email,
      role: json['role']?.toString() ?? 'STUDENT',
      isActive: activeRaw is bool
          ? activeRaw
          : activeRaw?.toString().toLowerCase() == 'true',
      createdAt: (json['createdAt'] ?? json['created_at'])?.toString(),
      phoneNumber: (json['phoneNumber'] ?? json['phone_number'])?.toString(),
      country: json['country']?.toString(),
      educationOrCareer:
          (json['educationOrCareer'] ?? json['education_or_career'])
              ?.toString(),
      icon: json['icon']?.toString(),
      visibility: json['visibility']?.toString() ?? 'PRIVATE',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': fullName,
    'fullName': fullName,
    'email': email,
    'role': role,
    'isActive': isActive,
    'createdAt': createdAt,
    'phoneNumber': phoneNumber,
    'country': country,
    'educationOrCareer': educationOrCareer,
    'icon': icon,
    'visibility': visibility,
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

class ProfileChange {
  const ProfileChange({
    required this.field,
    required this.oldValue,
    required this.newValue,
    required this.changedBy,
    required this.changedAt,
  });

  final String field;
  final String? oldValue;
  final String? newValue;
  final String changedBy;
  final String changedAt;

  factory ProfileChange.fromJson(Map<String, dynamic> json) => ProfileChange(
    field: json['field']?.toString() ?? '',
    oldValue: json['oldValue']?.toString(),
    newValue: json['newValue']?.toString(),
    changedBy: json['changedBy']?.toString() ?? 'STUDENT',
    changedAt: json['changedAt']?.toString() ?? '',
  );
}
