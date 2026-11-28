/// A configurable field on a product type — mirrors backend `ProductTypeFieldOut`.
class ProductTypeField {
  const ProductTypeField({
    required this.id,
    required this.name,
    required this.datatype,
    this.group = 'requirement',
    this.options = const [],
    this.routing = const {},
    this.required = false,
    this.sort = 0,
  });

  final String id;
  final String group; // requirement | reading
  final String name;
  final String datatype; // text | number | dropdown
  final List<String> options;
  final Map<String, dynamic> routing;
  final bool required;
  final int sort;

  bool get isNumber => datatype == 'number';
  bool get isDropdown => datatype == 'dropdown';
  bool get isReading => group == 'reading';
  bool get isRequirement => group == 'requirement';

  factory ProductTypeField.fromJson(Map<String, dynamic> j) => ProductTypeField(
        id: (j['id'] as String?) ?? '',
        group: (j['group'] as String?) ?? 'requirement',
        name: (j['name'] as String?) ?? '',
        datatype: (j['datatype'] as String?) ?? 'text',
        options: [for (final o in (j['options'] as List? ?? const [])) '$o'],
        routing: Map<String, dynamic>.from(j['routing'] as Map? ?? const {}),
        required: (j['required'] as bool?) ?? false,
        sort: (j['sort'] as num?)?.toInt() ?? 0,
      );
}

extension ProductTypeFieldGroups on ProductType {
  List<ProductTypeField> get requirementFields =>
      fields.where((f) => f.isRequirement).toList();
  List<ProductTypeField> get readingFields =>
      fields.where((f) => f.isReading).toList();
}

/// An admin-configured end-user product type — mirrors backend `ProductTypeOut`.
class ProductType {
  const ProductType({
    required this.id,
    required this.name,
    this.prefix,
    this.qtyEnabled = true,
    this.isActive = true,
    this.sort = 0,
    this.fields = const [],
  });

  final String id;
  final String name;
  /// Alphanumeric code prefix — products of this type are coded `PREFIX-00001`.
  final String? prefix;
  final bool qtyEnabled;
  final bool isActive;
  final int sort;
  final List<ProductTypeField> fields;

  factory ProductType.fromJson(Map<String, dynamic> j) => ProductType(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        prefix: j['prefix'] as String?,
        qtyEnabled: (j['qty_enabled'] as bool?) ?? true,
        isActive: (j['is_active'] as bool?) ?? true,
        sort: (j['sort'] as num?)?.toInt() ?? 0,
        fields: [
          for (final e in (j['fields'] as List? ?? const []))
            ProductTypeField.fromJson(e as Map<String, dynamic>),
        ],
      );
}
