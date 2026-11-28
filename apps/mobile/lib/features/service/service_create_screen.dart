import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/customer.dart';
import '../../data/models/order.dart';
import '../../data/models/service_request.dart';

/// Customer-support logs a new service request (SOW §22 overhaul):
/// customer → their order → products (multi-select + qty) → coverage/charge
/// preview → confirm contact/address → submit for service-manager review.
class ServiceCreateScreen extends ConsumerStatefulWidget {
  const ServiceCreateScreen({super.key, this.customer});

  /// Optional starting customer (when launched from a customer's page).
  final Customer? customer;

  @override
  ConsumerState<ServiceCreateScreen> createState() => _ServiceCreateScreenState();
}

class _ServiceCreateScreenState extends ConsumerState<ServiceCreateScreen> {
  Customer? _customer;
  String? _orderId;
  final _qty = <String, int>{}; // productId -> qty
  final _productNames = <String, String>{}; // productId -> name

  final _address = TextEditingController();
  final _contactName = TextEditingController();
  final _contactPhone = TextEditingController();
  final _complaint = TextEditingController();
  final _category = TextEditingController();
  ServiceType _type = ServiceType.repair;
  RequestSource _source = RequestSource.call;
  ServicePriority _priority = ServicePriority.medium;
  bool _contactPrefilled = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
    _prefillContact();
  }

  void _prefillContact() {
    final c = _customer;
    if (c == null || _contactPrefilled) return;
    _address.text = c.siteAddress ?? c.billingAddress ?? '';
    _contactName.text = c.name;
    _contactPhone.text = c.phone ?? '';
    _contactPrefilled = true;
  }

  @override
  void dispose() {
    for (final c in [_address, _contactName, _contactPhone, _complaint, _category]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m)));
  }

  /// Coverage across the selected products (best coverage wins), matched by
  /// product name against the customer's active warranties / AMCs. Informational
  /// — the authoritative coverage + charge are resolved server-side on create.
  /// For warranty cover, [onsite] tells support whether to send a technician
  /// (onsite) or have the unit brought in (offsite).
  ({String type, double charge, bool onsite}) _coverage(double normalCharge) {
    final names = _qty.entries
        .where((e) => e.value > 0)
        .map((e) => (_productNames[e.key] ?? '').toLowerCase())
        .toSet();
    if (names.isEmpty) return (type: 'none', charge: normalCharge, onsite: true);

    final warranties = ref.read(customerWarrantiesProvider(_customer!.id)).value ?? const [];
    final amcs = ref.read(customerAmcProvider(_customer!.id)).value ?? const [];
    final covering = warranties
        .where((w) => w.isActive && names.contains((w.productName ?? '').toLowerCase()))
        .toList();
    if (covering.isNotEmpty) {
      return (type: 'warranty', charge: 0, onsite: covering.first.isOnsite);
    }
    final hasAmc = amcs.any((a) =>
        a.status.wire == 'active' &&
        a.visitsRemaining > 0 &&
        names.contains((a.productName ?? '').toLowerCase()));
    if (hasAmc) return (type: 'amc', charge: 0, onsite: true);
    return (type: 'none', charge: normalCharge, onsite: true);
  }

  Future<void> _save() async {
    if (_customer == null) {
      _toast('Select a customer');
      return;
    }
    final items = [
      for (final e in _qty.entries)
        if (e.value > 0) {'product_id': e.key, 'quantity': e.value},
    ];
    if (_complaint.text.trim().isEmpty) {
      _toast('Describe the complaint');
      return;
    }
    setState(() => _saving = true);
    final body = <String, dynamic>{
      'customer_id': _customer!.id,
      if (_orderId != null) 'order_id': _orderId,
      'items': items,
      'service_type': _type.wire,
      'request_source': _source.wire,
      'priority': _priority.wire,
      'complaint': _complaint.text.trim(),
      if (_category.text.trim().isNotEmpty) 'service_category': _category.text.trim(),
      if (_address.text.trim().isNotEmpty) 'service_address': _address.text.trim(),
      if (_contactName.text.trim().isNotEmpty) 'contact_name': _contactName.text.trim(),
      if (_contactPhone.text.trim().isNotEmpty) 'contact_phone': _contactPhone.text.trim(),
    };
    try {
      await ref.read(serviceRepositoryProvider).create(body);
      await ref.read(servicesProvider.notifier).refresh();
      if (!mounted) return;
      _toast('Service request created — awaiting assignment');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: const Text('New service request')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        children: [
          _customerSection(),
          if (_customer != null) ...[
            const SizedBox(height: 18),
            _orderSection(),
            const SizedBox(height: 18),
            _coverageSection(),
            const SizedBox(height: 18),
            _detailsSection(),
            const SizedBox(height: 18),
            _contactSection(),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: 'Create request',
          icon: LucideIcons.plus,
          loading: _saving,
          onPressed: _customer == null ? null : _save,
        ),
      ),
    );
  }

  // --- Customer ---
  Widget _customerSection() {
    if (widget.customer != null) {
      return _card('Customer', [
        Text(widget.customer!.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        if ((widget.customer!.phone ?? '').isNotEmpty)
          Text(widget.customer!.phone!, style: AppText.small(context)),
      ]);
    }
    final customers = ref.watch(customersProvider);
    return _card('Customer', [
      customers.when(
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => Text('Could not load customers', style: AppText.small(context)),
        data: (list) => DropdownButtonFormField<String>(
          initialValue: _customer?.id,
          isExpanded: true,
          decoration: const InputDecoration(hintText: 'Choose a customer'),
          items: [for (final c in list) DropdownMenuItem(value: c.id, child: Text(c.name))],
          onChanged: (v) => setState(() {
            _customer = list.firstWhere((c) => c.id == v);
            _orderId = null;
            _qty.clear();
            _productNames.clear();
            _contactPrefilled = false;
            _prefillContact();
          }),
        ),
      ),
    ]);
  }

  // --- Order + products ---
  Widget _orderSection() {
    final ordersAsync = ref.watch(customerOrdersProvider(_customer!.id));
    return _card('Order & products', [
      ordersAsync.when(
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => Text('Could not load orders', style: AppText.small(context)),
        data: (orders) {
          if (orders.isEmpty) {
            return Text('This customer has no orders yet.', style: AppText.small(context));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _orderId,
                isExpanded: true,
                decoration: const InputDecoration(hintText: 'Choose the order under service'),
                items: [
                  for (final o in orders)
                    DropdownMenuItem(value: o.id, child: Text('${o.orderNumber} · ${o.customerName}')),
                ],
                onChanged: (v) => setState(() {
                  _orderId = v;
                  _qty.clear();
                  _productNames.clear();
                }),
              ),
              if (_orderId != null) ...[
                const SizedBox(height: 12),
                _productPicker(_orderId!),
              ],
            ],
          );
        },
      ),
    ]);
  }

  Widget _productPicker(String orderId) {
    final sheet = ref.watch(orderSerialsProvider(orderId));
    return sheet.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(),
      ),
      error: (e, _) => Text('Could not load order products', style: AppText.small(context)),
      data: (s) {
        if (s.lines.isEmpty) {
          return Text('No products found on this order.', style: AppText.small(context));
        }
        return Column(
          children: [
            for (final line in s.lines)
              if (line.productId != null) _productRow(line),
          ],
        );
      },
    );
  }

  Widget _productRow(OrderSerialLine line) {
    final id = line.productId!;
    _productNames[id] = line.productName;
    final n = _qty[id] ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(line.productName, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Ordered ${line.quantity}', style: AppText.small(context)),
            ]),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: n > 0 ? () => setState(() => _qty[id] = n - 1) : null,
            icon: const Icon(LucideIcons.minus, size: 18),
          ),
          Text('$n', style: const TextStyle(fontWeight: FontWeight.w700)),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: n < line.quantity ? () => setState(() => _qty[id] = n + 1) : null,
            icon: const Icon(LucideIcons.plus, size: 18),
          ),
        ],
      ),
    );
  }

  // --- Coverage & charge ---
  Widget _coverageSection() {
    final chargeAsync = ref.watch(serviceChargeConfigProvider);
    return _card('Coverage & charge', [
      chargeAsync.when(
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => Text('Could not load service charge', style: AppText.small(context)),
        data: (normal) {
          // Prefer the server's resolution (exact warranty/AMC match); the local
          // name-matched estimate covers loading/offline.
          final ids = [for (final e in _qty.entries) if (e.value > 0) e.key]..sort();
          final server = ids.isEmpty
              ? null
              : ref.watch(serviceCoveragePreviewProvider((_customer!.id, ids.join(',')))).value;
          final cov = server == null
              ? _coverage(normal)
              : (
                  type: server.type,
                  charge: server.charge,
                  onsite: server.warrantyCoverage != 'offsite',
                );
          final (label, tone, note) = switch (cov.type) {
            'warranty' => cov.onsite
                ? ('Warranty – Onsite', StatusTone.success,
                    'No labour charge. Onsite warranty — a technician visits the site.')
                : ('Warranty – Offsite', StatusTone.success,
                    'No labour charge. Offsite warranty — ask the customer to bring the unit in.'),
            'amc' => ('Under AMC', StatusTone.success, 'No labour charge — one visit consumed.'),
            _ => ('Chargeable', StatusTone.info, 'Standard labour charge applies.'),
          };
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                StatusPill(label: label, tone: tone),
                const Spacer(),
                Text(formatMoney(cov.charge),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ]),
              const SizedBox(height: 6),
              Text(note, style: AppText.small(context)),
              const SizedBox(height: 4),
              Text('Final charge is confirmed when the request is created.',
                  style: AppText.small(context)),
            ],
          );
        },
      ),
    ]);
  }

  // --- Request details ---
  Widget _detailsSection() {
    return _card('Request', [
      Row(children: [
        Expanded(
          child: LabeledField(
            label: 'Type',
            child: DropdownButtonFormField<ServiceType>(
              initialValue: _type,
              isExpanded: true,
              items: [for (final t in ServiceType.values) DropdownMenuItem(value: t, child: Text(t.label))],
              onChanged: (v) => setState(() => _type = v ?? ServiceType.repair),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LabeledField(
            label: 'Priority',
            child: DropdownButtonFormField<ServicePriority>(
              initialValue: _priority,
              isExpanded: true,
              items: [
                for (final p in ServicePriority.values) DropdownMenuItem(value: p, child: Text(p.label))
              ],
              onChanged: (v) => setState(() => _priority = v ?? ServicePriority.medium),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      LabeledField(
        label: 'Source',
        child: DropdownButtonFormField<RequestSource>(
          initialValue: _source,
          isExpanded: true,
          items: [for (final s in RequestSource.values) DropdownMenuItem(value: s, child: Text(s.label))],
          onChanged: (v) => setState(() => _source = v ?? RequestSource.call),
        ),
      ),
      const SizedBox(height: 12),
      LabeledField(
        label: 'Category (optional)',
        child: TextField(
          controller: _category,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'e.g. Battery, Display, Noise'),
        ),
      ),
      const SizedBox(height: 12),
      LabeledField(
        label: 'Complaint / issue *',
        child: TextField(
          controller: _complaint,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Describe the problem'),
        ),
      ),
    ]);
  }

  // --- Contact & address ---
  Widget _contactSection() {
    return _card('Service location & contact', [
      LabeledField(
        label: 'Service address',
        child: TextField(
          controller: _address,
          maxLines: 2,
          decoration: const InputDecoration(hintText: 'Where the visit happens'),
        ),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: LabeledField(
            label: 'Contact name',
            child: TextField(controller: _contactName, decoration: const InputDecoration(isDense: true)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LabeledField(
            label: 'Contact phone',
            child: TextField(
              controller: _contactPhone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(isDense: true),
            ),
          ),
        ),
      ]),
    ]);
  }

  Widget _card(String title, List<Widget> children) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(),
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: mutedColor(context))),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );
}
