/// Compact franchise reference embedded in `UserOut`.
class FranchiseBrief {
  const FranchiseBrief({required this.id, required this.name, required this.code});

  final String id;
  final String name;
  final String code;

  factory FranchiseBrief.fromJson(Map<String, dynamic> json) => FranchiseBrief(
        id: json['id'] as String,
        name: (json['name'] as String?) ?? '',
        code: (json['code'] as String?) ?? '',
      );
}

/// Full franchise — mirrors `backend/app/schemas/franchise.py::FranchiseOut`.
class Franchise {
  const Franchise({
    required this.id,
    required this.name,
    required this.code,
    this.type = 'franchise',
    this.address,
    this.phone,
    this.email,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String code;
  final String type;
  final String? address;
  final String? phone;
  final String? email;
  final bool isActive;

  factory Franchise.fromJson(Map<String, dynamic> json) => Franchise(
        id: json['id'] as String,
        name: (json['name'] as String?) ?? '',
        code: (json['code'] as String?) ?? '',
        type: (json['type'] as String?) ?? 'franchise',
        address: json['address'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
        isActive: (json['is_active'] as bool?) ?? true,
      );
}
