import 'franchise.dart';
import 'role.dart';

/// Current/managed user — mirrors `backend/app/schemas/user.py::UserOut`.
class User {
  const User({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.phone,
    this.franchiseId,
    this.franchise,
    this.isActive = true,
    this.isVerified = false,
    this.avatarUrl,
    this.accentColor = '#7A5AF8',
    this.theme = 'system',
    this.lastLoginAt,
    this.createdAt,
  });

  final String id;
  final String email;
  final String fullName;
  final Role role;
  final String? phone;
  final String? franchiseId;
  final FranchiseBrief? franchise;
  final bool isActive;
  final bool isVerified;
  final String? avatarUrl;
  final String accentColor;
  final String theme; // light | dark | system
  final DateTime? lastLoginAt;
  final DateTime? createdAt;

  String get firstName {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? email : parts.first;
  }

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return email.isNotEmpty ? email[0].toUpperCase() : '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as String,
        email: (json['email'] as String?) ?? '',
        fullName: (json['full_name'] as String?) ?? '',
        role: Role.fromWire(json['role'] as String?),
        phone: json['phone'] as String?,
        franchiseId: json['franchise_id'] as String?,
        franchise: json['franchise'] is Map<String, dynamic>
            ? FranchiseBrief.fromJson(json['franchise'] as Map<String, dynamic>)
            : null,
        isActive: (json['is_active'] as bool?) ?? true,
        isVerified: (json['is_verified'] as bool?) ?? false,
        avatarUrl: json['avatar_url'] as String?,
        accentColor: (json['accent_color'] as String?) ?? '#7A5AF8',
        theme: (json['theme'] as String?) ?? 'system',
        lastLoginAt: DateTime.tryParse(json['last_login_at'] as String? ?? ''),
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}
