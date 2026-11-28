import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../data/models/customer.dart';
import 'customer_detail_screen.dart';
import 'customer_form_screen.dart';

/// The Customers tab (SOW §4): searchable list of the franchise's customers.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(customersProvider);
    final customers = async.value;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'New customer',
        onPressed: () async {
          final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
            MaterialPageRoute(builder: (_) => const CustomerFormScreen()),
          );
          if (saved == true) ref.read(customersProvider.notifier).refresh();
        },
        child: const Icon(LucideIcons.plus),
      ),
      body: Column(
        children: [
          ListHeader(
            count: customers == null ? 'Your customers' : countLabel(customers.length, 'customer'),
            searchHint: 'Search name, phone or email',
            onSearch: (v) => setState(() => _search = v),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(customersProvider.notifier).refresh(),
              child: async.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorRetry.list(
                  message: e.toString(),
                  onRetry: () => ref.read(customersProvider.notifier).refresh(),
                ),
                data: (customers) {
                  if (customers.isEmpty) {
                    return EmptyState.list(
                      icon: LucideIcons.users,
                      title: 'No customers yet',
                      subtitle: 'Won leads become customers automatically.',
                    );
                  }
                  final filtered = customers
                      .where((c) => matchesQuery(_search, [c.name, c.phone, c.email, c.code]))
                      .toList();
                  if (filtered.isEmpty) return ListNote(text: 'No customers match "$_search"');
                  return ListView.separated(
                    padding: kListPaddingFab.copyWith(top: 12),
                    itemCount: filtered.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => i == filtered.length
                        ? const ListEnd()
                        : _CustomerCard(customer: filtered[i]),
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

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.customer});
  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final c = customer;
    String dash(String? v) => (v ?? '').isEmpty ? '—' : v!;
    return RecordCard(
      title: c.name,
      subtitle: [
        if ((c.code ?? '').isNotEmpty) c.code!,
        if (c.createdAt != null) 'since ${formatShortDate(c.createdAt)}',
      ].join(' · '),
      status: Icon(LucideIcons.chevronRight, size: 18, color: mutedColor(context)),
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => CustomerDetailScreen(customerId: c.id)),
      ),
      facts: [
        Fact('Phone', dash(c.phone), flex: 12),
        Fact('State', dash(c.state), flex: 9),
        Fact('GSTIN', dash(c.gstin), flex: 13),
      ],
      footLeft: (c.siteAddress ?? '').isNotEmpty ? c.siteAddress : c.email,
    );
  }
}
