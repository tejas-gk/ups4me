import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import 'auth_scaffold.dart';

enum SetPasswordMode { activate, reset }

class SetPasswordScreen extends ConsumerStatefulWidget {
  const SetPasswordScreen({super.key, required this.mode, this.token});

  final SetPasswordMode mode;
  final String? token;

  @override
  ConsumerState<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends ConsumerState<SetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _token =
      TextEditingController(text: widget.token ?? '');
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _done = false;
  String? _error;

  bool get _isActivate => widget.mode == SetPasswordMode.activate;

  @override
  void dispose() {
    _token.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = _token.text.trim();
      if (_isActivate) {
        final user =
            await ref.read(authRepositoryProvider).setPassword(token, _password.text);
        ref.read(sessionProvider.notifier).completeLogin(user);
        // Router redirects to '/' once the session is authenticated.
      } else {
        await ref.read(authRepositoryProvider).resetPassword(token, _password.text);
        if (mounted) setState(() => _done = true);
      }
    } on ApiError catch (e) {
      if (mounted) {
        setState(() => _error = e.code == 'invalid_token'
            ? 'This link is invalid or has expired. Request a new one.'
            : e.message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return AuthScaffold(
        title: 'Password updated',
        description: 'Your password has been reset. You can now sign in.',
        child: PrimaryButton(
          label: 'Continue to sign in',
          onPressed: () => context.go('/login'),
        ),
      );
    }

    return AuthScaffold(
      title: _isActivate ? 'Activate your account' : 'Reset your password',
      description: _isActivate
          ? 'Set a password to finish setting up your account.'
          : 'Choose a new password for your account.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthErrorBanner(message: _error!),
            if ((widget.token ?? '').isEmpty) ...[
              LabeledField(
                label: _isActivate ? 'Activation code' : 'Reset code',
                child: TextFormField(
                  controller: _token,
                  decoration: const InputDecoration(
                    hintText: 'Paste the code from your email',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter the code' : null,
                ),
              ),
              const SizedBox(height: 16),
            ],
            LabeledField(
              label: 'New password',
              child: PasswordField(
                controller: _password,
                validator: (v) => (v == null || v.length < 8)
                    ? 'At least 8 characters'
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            LabeledField(
              label: 'Confirm password',
              child: PasswordField(
                controller: _confirm,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                validator: (v) =>
                    v != _password.text ? 'Passwords do not match' : null,
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: _isActivate ? 'Activate account' : 'Reset password',
              loading: _loading,
              onPressed: _submit,
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => context.go('/login'),
              child: const Text('Back to sign in'),
            ),
          ],
        ),
      ),
    );
  }
}
