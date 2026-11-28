import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/checklist_item.dart';

/// Pre-installation site-readiness checklist (assigned → site_verified).
/// The technician confirms the site is ready before installing; once every
/// required item is checked and saved, the backend advances the job.
class ChecklistScreen extends ConsumerStatefulWidget {
  const ChecklistScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends ConsumerState<ChecklistScreen> {
  List<ChecklistItem>? _items;
  Object? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items =
          await ref.read(installationsRepositoryProvider).getChecklist(widget.jobId);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool get _allRequiredChecked =>
      _items != null &&
      _items!.isNotEmpty &&
      _items!.where((i) => i.required).every((i) => i.checked);

  Future<void> _save() async {
    final items = _items;
    if (items == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(installationsRepositoryProvider).saveChecklist(widget.jobId, items);
      ref.invalidate(jobProvider(widget.jobId));
      await ref.read(jobsProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_allRequiredChecked
              ? 'Site verified — ready to install'
              : 'Checklist saved'),
        ));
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
      appBar: HeroAppBar(title: const Text('Site checklist')),
      body: _buildBody(),
      bottomNavigationBar: _items == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: PrimaryButton(
                label: _allRequiredChecked ? 'Save — site verified' : 'Save checklist',
                icon: LucideIcons.check,
                loading: _saving,
                onPressed: _save,
              ),
            ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return ErrorRetry(
        message: _error.toString(),
        onRetry: () {
          setState(() => _error = null);
          _load();
        },
      );
    }
    final items = _items;
    if (items == null) return const LoadingView();

    final done = items.where((i) => i.checked).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      children: [
        _ProgressHeader(done: done, total: items.length),
        const SizedBox(height: 14),
        for (final item in items) _CheckRow(item: item, onChanged: (v) {
          setState(() => item.checked = v);
        }),
      ],
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final complete = total > 0 && done == total;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconTile(
            icon: complete ? LucideIcons.shieldCheck : LucideIcons.clipboardList,
            color: complete
                ? AppStatus.foreground(StatusTone.success, Theme.of(context).brightness == Brightness.dark)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  complete ? 'Site ready to install' : 'Verify site readiness',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  '$done of $total checks complete',
                  style: TextStyle(fontSize: 13, color: mutedColor(context)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.item, required this.onChanged});
  final ChecklistItem item;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => onChanged(!item.checked),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Checkbox(
                value: item.checked,
                onChanged: (v) => onChanged(v ?? false),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  item.label,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
