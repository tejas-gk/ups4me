import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/user.dart';
import 'technician_form_screen.dart';

/// Service manager's "Technicians" tab (batch12b): the bench they administer, and
/// where they register new technicians. The shell supplies the AppBar.
class TechniciansScreen extends ConsumerStatefulWidget {
  const TechniciansScreen({super.key});

  @override
  ConsumerState<TechniciansScreen> createState() => _TechniciansScreenState();
}

class _TechniciansScreenState extends ConsumerState<TechniciansScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(techniciansAdminProvider);
    final techs = async.value;
    final canManage = ref.watch(sessionProvider).value?.role.canManageTechnicians ?? false;
    final pending = techs?.where((t) => t.isActive && !t.isVerified).length ?? 0;
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton(
              heroTag: null,
              tooltip: 'New technician',
              onPressed: () async {
                final created = await Navigator.of(context, rootNavigator: true).push<bool>(
                  MaterialPageRoute(builder: (_) => const TechnicianFormScreen()),
                );
                if (created == true) {
                  ref.read(techniciansAdminProvider.notifier).refresh();
                }
              },
              child: const Icon(LucideIcons.userPlus),
            )
          : null,
      body: Column(
        children: [
          ListHeader(
            count: techs == null ? 'Your bench' : countLabel(techs.length, 'technician'),
            attention: pending == 0 ? null : '$pending yet to sign in',
            searchHint: 'Search name, email or phone',
            onSearch: (q) => setState(() => _query = q),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(techniciansAdminProvider.notifier).refresh(),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: e.toString(),
                  onRetry: () => ref.read(techniciansAdminProvider.notifier).refresh(),
                ),
                data: (techs) {
                  if (techs.isEmpty) {
                    return EmptyState.list(
                      icon: LucideIcons.hardHat,
                      title: 'No technicians yet',
                      subtitle: 'Register a technician to build your bench.',
                    );
                  }
                  final filtered = techs
                      .where((t) => matchesQuery(_query, [t.fullName, t.email, t.phone]))
                      .toList();
                  if (filtered.isEmpty) return ListNote(text: 'No technicians match "$_query"');
                  return ListView.separated(
                    padding: kListPaddingFab.copyWith(top: 12),
                    itemCount: filtered.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) =>
                        i == filtered.length ? const ListEnd() : _TechnicianCard(user: filtered[i]),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TechnicianCard extends StatelessWidget {
  const _TechnicianCard({required this.user});
  final User user;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final (label, tone) = !u.isActive
        ? ('Deactivated', StatusTone.neutral)
        : u.isVerified
            ? ('Active', StatusTone.success)
            : ('Invited', StatusTone.warning);
    return RecordCard(
      title: u.fullName,
      subtitle: u.email,
      status: StatusPill(label: label, tone: tone),
      facts: [
        Fact('Phone', (u.phone ?? '').isEmpty ? '—' : u.phone!, flex: 12),
        Fact('Last sign-in', u.lastLoginAt == null ? 'Never' : formatShortDate(u.lastLoginAt), flex: 10),
        Fact('Joined', formatShortDate(u.createdAt), flex: 9),
      ],
    );
  }
}
