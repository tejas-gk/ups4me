import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';

/// Register a new technician (batch12b). A service manager provisions onto their
/// own bench — the server stamps the franchise from the manager's account, so no
/// franchise picker is shown (or accepted).
class TechnicianFormScreen extends ConsumerStatefulWidget {
  const TechnicianFormScreen({super.key});

  @override
  ConsumerState<TechnicianFormScreen> createState() => _TechnicianFormScreenState();
}

class _TechnicianFormScreenState extends ConsumerState<TechnicianFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_fullName, _email, _phone]) {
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
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      // No password: the backend emails a set-password link.
      await ref.read(usersRepositoryProvider).create({
        'full_name': _fullName.text.trim(),
        'email': _email.text.trim(),
        'role': 'technician',
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      });
      if (!mounted) return;
      _toast('Technician registered — a set-password email was sent');
      Navigator.of(context).pop(true);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final branch = ref.watch(sessionProvider).value?.franchise?.name;
    return Scaffold(
      appBar: HeroAppBar(title: const Text('New technician')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          children: [
            LabeledField(
              label: 'Full name',
              child: TextFormField(
                controller: _fullName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'e.g. Ravi Kumar'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Email',
              child: TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(hintText: 'name@example.com'),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return 'Required';
                  if (!t.contains('@') || !t.contains('.')) return 'Enter a valid email';
                  return null;
                },
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Phone',
              child: TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: 'Optional'),
              ),
            ),
            const SizedBox(height: 18),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.info, size: 16, color: mutedColor(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      branch == null
                          ? 'The technician joins your franchise and gets an email to set their password.'
                          : 'The technician joins $branch and gets an email to set their password.',
                      style: TextStyle(fontSize: 12.5, color: mutedColor(context)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: PrimaryButton(
          label: 'Register technician',
          icon: LucideIcons.check,
          loading: _saving,
          onPressed: _save,
        ),
      ),
    );
  }
}
