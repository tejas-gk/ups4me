/// A supplier — mirrors backend `VendorOut`.
class Vendor {
  const Vendor({
    required this.id,
    required this.code,
    required this.name,
    this.contactPerson,
    this.phone,
    this.email,
    this.address,
    this.gstin,
    this.pan,
    this.isActive = true,
  });

  final String id;
  final String code;
  final String name;
  final String? contactPerson;
  final String? phone;
  final String? email;
  final String? address;
  final String? gstin;
  final String? pan;
  final bool isActive;

  factory Vendor.fromJson(Map<String, dynamic> j) => Vendor(
        id: j['id'] as String,
        code: (j['code'] as String?) ?? '',
        name: (j['name'] as String?) ?? '',
        contactPerson: j['contact_person'] as String?,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        address: j['address'] as String?,
        gstin: j['gstin'] as String?,
        pan: j['pan'] as String?,
        isActive: (j['is_active'] as bool?) ?? true,
      );
}
