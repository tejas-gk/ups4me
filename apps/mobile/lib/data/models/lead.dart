import '../../core/theme/tokens.dart';

/// Sales-funnel status — mirrors backend `LeadStatus`.
enum LeadStatus {
  newLead('new', 'New', StatusTone.neutral),
  contacted('contacted', 'Contacted', StatusTone.info),
  requirementCollected('requirement_collected', 'Requirement collected', StatusTone.info),
  qualified('qualified', 'Qualified', StatusTone.warning),
  quotationSent('quotation_sent', 'Quotation sent', StatusTone.info),
  negotiation('negotiation', 'Negotiation', StatusTone.warning),
  won('won', 'Won', StatusTone.success),
  lost('lost', 'Lost', StatusTone.danger);

  const LeadStatus(this.wire, this.label, this.tone);

  final String wire;
  final String label;
  final StatusTone tone;

  static LeadStatus fromWire(String? v) =>
      LeadStatus.values.firstWhere((s) => s.wire == v, orElse: () => LeadStatus.newLead);
}

/// Lead source (SOW §2). `wire` matches the backend `LeadSource` enum.
enum LeadSource {
  directCall('direct_call', 'Direct call'),
  reference('reference', 'Reference'),
  digitalAd('digital_ad', 'Digital ad'),
  dealer('dealer', 'Dealer'),
  existingCustomer('existing_customer', 'Existing customer'),
  socialMedia('social_media', 'Social media'),
  websiteForm('website_form', 'Website form'),
  whatsapp('whatsapp', 'WhatsApp'),
  email('email', 'Email'),
  sms('sms', 'SMS'),
  walkIn('walk_in', 'Walk-in');

  const LeadSource(this.wire, this.label);
  final String wire;
  final String label;

  static LeadSource? fromWire(String? v) {
    for (final s in LeadSource.values) {
      if (s.wire == v) return s;
    }
    return null;
  }
}

/// Application type (SOW §2).
enum ApplicationType {
  home('home', 'Home'),
  industrial('industrial', 'Industrial'),
  commercial('commercial', 'Commercial'),
  office('office', 'Office'),
  amc('amc', 'AMC'),
  other('other', 'Other');

  const ApplicationType(this.wire, this.label);
  final String wire;
  final String label;

  static ApplicationType? fromWire(String? v) {
    for (final a in ApplicationType.values) {
      if (a.wire == v) return a;
    }
    return null;
  }
}

/// One requirement line on a lead — an admin-configured product type plus the
/// dynamic field values captured for it. Mirrors backend `LeadRequirementItemOut`.
class LeadRequirementItem {
  const LeadRequirementItem({
    this.productTypeId,
    this.productTypeName,
    required this.quantity,
    this.values = const {},
  });

  final String? productTypeId;
  final String? productTypeName;
  final int quantity;
  final Map<String, dynamic> values;

  factory LeadRequirementItem.fromJson(Map<String, dynamic> j) => LeadRequirementItem(
        productTypeId: j['product_type_id'] as String?,
        productTypeName: j['product_type_name'] as String?,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        values: Map<String, dynamic>.from(j['values'] as Map? ?? const {}),
      );

  Map<String, dynamic> toJson() => {
        if (productTypeId != null) 'product_type_id': productTypeId,
        'quantity': quantity,
        'values': values,
      };

  String get summary {
    final vals = values.entries
        .where((e) => e.value != null && '${e.value}'.isNotEmpty)
        .map((e) => '${e.key}: ${e.value}')
        .join(' · ');
    final name = productTypeName ?? 'Item';
    return '$quantity× $name${vals.isNotEmpty ? ' ($vals)' : ''}';
  }
}

/// A lead — mirrors backend `LeadOut`.
class Lead {
  const Lead({
    required this.id,
    required this.leadNumber,
    required this.customerName,
    required this.status,
    this.franchiseId,
    this.phone,
    this.city,
    this.taluk,
    this.address,
    this.pincode,
    this.email,
    this.source,
    this.applicationType,
    this.requirements = const [],
    this.franchiseZone,
    this.assignedToId,
    this.assignedToName,
    this.nextFollowUp,
    this.inquiryDate,
    this.notes,
    this.convertedCustomerId,
    this.createdAt,
  });

  final String id;
  final String leadNumber;
  final String customerName;
  final LeadStatus status;
  final String? franchiseId;
  final String? phone;
  final String? city;
  final String? taluk;
  /// Street address captured on the lead — reused as the billing address at convert.
  final String? address;
  final String? pincode;
  final String? email;
  final LeadSource? source;
  final ApplicationType? applicationType;
  final List<LeadRequirementItem> requirements;
  final String? franchiseZone;
  final String? assignedToId;
  final String? assignedToName;
  final DateTime? nextFollowUp;
  /// Business "Inquiry Date" — defaults to creation time but editable.
  final DateTime? inquiryDate;
  final String? notes;
  final String? convertedCustomerId;
  final DateTime? createdAt;

  bool get isConverted => convertedCustomerId != null;

  String? get requirementSummary =>
      requirements.isEmpty ? null : requirements.map((r) => r.summary).join(', ');

  String? get locationLabel {
    final parts = [taluk, city].where((p) => (p ?? '').isNotEmpty).toList();
    return parts.isEmpty ? null : parts.join(', ');
  }

  /// Complete postal address — "address, taluk, city - pincode" — skipping empty
  /// parts (mirrors the backend's `lead_full_address`). Null when nothing is set.
  String? get fullAddress {
    final head = [address, taluk, city]
        .map((p) => (p ?? '').trim())
        .where((p) => p.isNotEmpty)
        .join(', ');
    final pin = (pincode ?? '').trim();
    final full = pin.isEmpty ? head : (head.isEmpty ? pin : '$head - $pin');
    return full.isEmpty ? null : full;
  }

  factory Lead.fromJson(Map<String, dynamic> j) => Lead(
        id: j['id'] as String,
        leadNumber: (j['lead_number'] as String?) ?? '',
        customerName: (j['customer_name'] as String?) ?? '',
        status: LeadStatus.fromWire(j['status'] as String?),
        franchiseId: j['franchise_id'] as String?,
        phone: j['phone'] as String?,
        city: j['city'] as String?,
        taluk: j['taluk'] as String?,
        address: j['address'] as String?,
        pincode: j['pincode'] as String?,
        email: j['email'] as String?,
        source: LeadSource.fromWire(j['source'] as String?),
        applicationType: ApplicationType.fromWire(j['application_type'] as String?),
        requirements: [
          for (final e in (j['requirements'] as List<dynamic>? ?? []))
            LeadRequirementItem.fromJson(e as Map<String, dynamic>),
        ],
        franchiseZone: j['franchise_zone'] as String?,
        assignedToId: j['assigned_to_id'] as String?,
        assignedToName: j['assigned_to_name'] as String?,
        nextFollowUp: DateTime.tryParse(j['next_follow_up'] as String? ?? ''),
        inquiryDate: DateTime.tryParse(j['inquiry_date'] as String? ?? ''),
        notes: j['notes'] as String?,
        convertedCustomerId: j['converted_customer_id'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
