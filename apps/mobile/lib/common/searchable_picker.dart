import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'ui.dart';
import '../core/theme/tokens.dart';

/// One selectable row in a [SearchablePickerScreen].
class PickerOption {
  const PickerOption({required this.id, required this.label, this.subtitle});
  final String id;
  final String label;
  final String? subtitle;
}

/// Open a full-screen, searchable single-select picker and return the choice
/// (or null if dismissed). Used wherever a long list outgrows a dropdown.
Future<PickerOption?> showSearchablePicker(
  BuildContext context, {
  required String title,
  required List<PickerOption> options,
  String hint = 'Search…',
}) {
  return Navigator.of(context, rootNavigator: true).push<PickerOption>(
    MaterialPageRoute(
      builder: (_) => SearchablePickerScreen(title: title, options: options, hint: hint),
    ),
  );
}

class SearchablePickerScreen extends StatefulWidget {
  const SearchablePickerScreen({
    super.key,
    required this.title,
    required this.options,
    this.hint = 'Search…',
  });

  final String title;
  final List<PickerOption> options;
  final String hint;

  @override
  State<SearchablePickerScreen> createState() => _SearchablePickerScreenState();
}

class _SearchablePickerScreenState extends State<SearchablePickerScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.options
        : widget.options
            .where((o) =>
                o.label.toLowerCase().contains(q) ||
                (o.subtitle ?? '').toLowerCase().contains(q))
            .toList();
    return Scaffold(
      appBar: HeroAppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                hintText: widget.hint,
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(child: Text('No matches', style: TextStyle(color: mutedColor(context))))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final o = filtered[i];
                      return AppCard(
                        padding: const EdgeInsets.all(14),
                        onTap: () => Navigator.of(context).pop(o),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(o.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  if ((o.subtitle ?? '').isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(o.subtitle!, style: AppText.small(context)),
                                    ),
                                ],
                              ),
                            ),
                            Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// A form field that opens [showSearchablePicker] on tap and shows the current
/// selection — a drop-in replacement for a dropdown over a long list.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.value,
    required this.hint,
    required this.onTap,
    this.onClear,
  });

  final String? value;
  final String hint;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final has = (value ?? '').isNotEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.control),
      child: InputDecorator(
        decoration: const InputDecoration(isDense: true),
        child: Row(
          children: [
            Expanded(
              child: Text(
                has ? value! : hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: has ? null : mutedColor(context)),
              ),
            ),
            if (has && onClear != null)
              GestureDetector(
                onTap: onClear,
                child: Icon(LucideIcons.x, size: 16, color: mutedColor(context)),
              )
            else
              Icon(LucideIcons.chevronDown, size: 18, color: mutedColor(context)),
          ],
        ),
      ),
    );
  }
}
