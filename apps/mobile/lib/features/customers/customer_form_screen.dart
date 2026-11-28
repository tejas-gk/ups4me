import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../data/models/customer.dart';

/// Create or edit a customer (SOW §5). Returns true on save.
class CustomerFormScreen extends ConsumerStatefulWidget {
  const CustomerFormScreen({super.key, this.customer});
  final Customer? customer;

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends ConsumerState<CustomerFormScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _site = TextEditingController();
  final _billing = TextEditingController();
  final _gstin = TextEditingController();
  final _state = TextEditingController();
  final _stateCode = TextEditingController();
  final _notes = TextEditingController();
  bool _busy = false;

  bool get _editing => widget.customer != null;

  @override
  void initState() {
    super.initState();
    final c = widget.customer;
    if (c != null) {
      _name.text = c.name;
      _phone.text = c.phone ?? '';
      _email.text = c.email ?? '';
      _site.text = c.siteAddress ?? '';
      _billing.text = c.billingAddress ?? '';
      _gstin.text = c.gstin ?? '';
      _state.text = c.state ?? '';
      _stateCode.text = c.stateCode ?? '';
      _notes.text = c.notes ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _site, _billing, _gstin, _state, _stateCode, _notes]) {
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

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      _toast('Name is required');
      return;
    }
    final body = {
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'email': _email.text.trim(),
      'site_address': _site.text.trim(),
      'billing_address': _billing.text.trim(),
      'gstin': _gstin.text.trim(),
      'state': _state.text.trim(),
      'state_code': _stateCode.text.trim(),
      'notes': _notes.text.trim(),
    };
    setState(() => _busy = true);
    try {
      final repo = ref.read(customersRepositoryProvider);
      if (_editing) {
        await repo.update(widget.customer!.id, body);
      } else {
        await repo.create(body);
      }
      ref.invalidate(customersProvider);
      if (!mounted) return;
      _toast(_editing ? 'Customer updated' : 'Customer created');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: Text(_editing ? 'Edit customer' : 'New customer')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          LabeledField(label: 'Name', child: TextField(controller: _name)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: LabeledField(label: 'Phone', child: TextField(controller: _phone, keyboardType: TextInputType.phone))),
            const SizedBox(width: 12),
            Expanded(child: LabeledField(label: 'Email', child: TextField(controller: _email, keyboardType: TextInputType.emailAddress))),
          ]),
          const SizedBox(height: 12),
          LabeledField(label: 'Site address', child: TextField(controller: _site, maxLines: 2)),
          const SizedBox(height: 12),
          LabeledField(label: 'Billing address', child: TextField(controller: _billing, maxLines: 2)),
          const SizedBox(height: 12),
          LabeledField(label: 'GSTIN', child: TextField(controller: _gstin)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(flex: 2, child: LabeledField(label: 'State', child: TextField(controller: _state))),
            const SizedBox(width: 12),
            Expanded(child: LabeledField(label: 'State code', child: TextField(controller: _stateCode, keyboardType: TextInputType.number))),
          ]),
          const SizedBox(height: 12),
          LabeledField(label: 'Notes', child: TextField(controller: _notes, maxLines: 2)),
          const SizedBox(height: 20),
          PrimaryButton(
            label: _editing ? 'Save changes' : 'Create customer',
            icon: LucideIcons.check,
            loading: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
