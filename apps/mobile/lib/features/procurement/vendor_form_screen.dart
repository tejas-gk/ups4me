import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';

/// Create a vendor (warehouse).
class VendorFormScreen extends ConsumerStatefulWidget {
  const VendorFormScreen({super.key});

  @override
  ConsumerState<VendorFormScreen> createState() => _VendorFormScreenState();
}

class _VendorFormScreenState extends ConsumerState<VendorFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _contact = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _gstin = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _contact, _phone, _email, _gstin]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final body = <String, dynamic>{
      // Code is auto-generated server-side (VN-00001).
      'name': _name.text.trim(),
      if (_contact.text.trim().isNotEmpty) 'contact_person': _contact.text.trim(),
      if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_gstin.text.trim().isNotEmpty) 'gstin': _gstin.text.trim(),
    };
    try {
      await ref.read(vendorsRepositoryProvider).create(body);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Vendor added')));
      Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HeroAppBar(title: const Text('New vendor')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            LabeledField(
              label: 'Name',
              child: TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Supplier name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(label: 'Contact person (optional)', child: TextFormField(controller: _contact)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: LabeledField(label: 'Phone', child: TextFormField(controller: _phone, keyboardType: TextInputType.phone))),
              const SizedBox(width: 12),
              Expanded(child: LabeledField(label: 'GSTIN', child: TextFormField(controller: _gstin))),
            ]),
            const SizedBox(height: 14),
            LabeledField(label: 'Email (optional)', child: TextFormField(controller: _email, keyboardType: TextInputType.emailAddress)),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(label: 'Add vendor', icon: LucideIcons.plus, loading: _saving, onPressed: _save),
      ),
    );
  }
}
