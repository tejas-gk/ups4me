import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import 'auth_scaffold.dart';

enum _VerifyStatus { idle, loading, success, error }

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, this.token});

  final String? token;

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  late final TextEditingController _token =
      TextEditingController(text: widget.token ?? '');
  _VerifyStatus _status = _VerifyStatus.idle;
  String _message = '';

  @override
  void initState() {
    super.initState();
    if ((widget.token ?? '').isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _verify());
    }
  }

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final token = _token.text.trim();
    if (token.isEmpty) {
      setState(() {
        _status = _VerifyStatus.error;
        _message = 'Enter the verification code from your email.';
      });
      return;
    }
    setState(() => _status = _VerifyStatus.loading);
    try {
      await ref.read(authRepositoryProvider).verifyEmail(token);
      if (mounted) setState(() => _status = _VerifyStatus.success);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _status = _VerifyStatus.error;
          _message = e.code == 'invalid_token'
              ? 'This verification link is invalid or has expired.'
              : e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Email verification',
      child: switch (_status) {
        _VerifyStatus.loading => const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          ),
        _VerifyStatus.success => _Result(
            icon: LucideIcons.checkCircle2,
            color: const Color(0xFF146B40),
            title: 'Email verified',
            body: 'Your email has been confirmed. You can now sign in.',
            onContinue: () => context.go('/login'),
          ),
        _VerifyStatus.error => _Result(
            icon: LucideIcons.xCircle,
            color: Theme.of(context).colorScheme.error,
            title: 'Verification failed',
            body: _message,
            onContinue: () => context.go('/login'),
          ),
        _VerifyStatus.idle => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LabeledField(
                label: 'Verification code',
                child: TextFormField(
                  controller: _token,
                  decoration: const InputDecoration(
                    hintText: 'Paste the code from your email',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(label: 'Verify email', onPressed: _verify),
            ],
          ),
      },
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.onContinue,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(icon, color: color, size: 48),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(body, textAlign: TextAlign.center, style: TextStyle(color: mutedColor(context))),
        const SizedBox(height: 20),
        PrimaryButton(label: 'Continue to sign in', onPressed: onContinue),
      ],
    );
  }
}
