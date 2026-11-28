import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/providers.dart';
import '../../common/format.dart';
import '../../common/ui.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/customer.dart';
import '../../data/models/role.dart';
import '../activity/activity_screen.dart';
import '../invoices/pdf_open.dart';
import '../orders/order_detail_screen.dart' show showLinkDialog;
import '../service/service_create_screen.dart';
import '../warranties/sell_extended_warranty_screen.dart';
import 'customer_form_screen.dart';
import 'customer_order_screen.dart';

/// Comprehensive per-customer record: profile + orders, invoices, warranties,
/// AMCs and products — all documents downloadable (SOW §5).
class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerProvider(customerId));
    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: HeroAppBar(leading: detailBackLeading(context), 
          title: Text(async.value?.name ?? 'Customer'),
          actions: [
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(LucideIcons.pencil, size: 18),
              onPressed: async.value == null
                  ? null
                  : () async {
                      final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
                        builder: (_) => CustomerFormScreen(customer: async.value),
                      ));
                      if (saved == true) ref.invalidate(customerProvider(customerId));
                    },
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Orders'),
              Tab(text: 'Invoices'),
              Tab(text: 'Warranties'),
              Tab(text: 'AMCs'),
              Tab(text: 'Products'),
              Tab(text: 'Activity'),
            ],
          ),
        ),
        body: async.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorRetry(
            message: 'Could not load the customer',
            onRetry: () => ref.invalidate(customerProvider(customerId)),
          ),
          data: (c) => TabBarView(
            children: [
              _OverviewTab(customer: c),
              _OrdersTab(customerId: customerId),
              _InvoicesTab(customerId: customerId),
              _WarrantiesTab(customerId: customerId),
              _AmcTab(customerId: customerId),
              _ProductsTab(customerId: customerId),
              ActivityList(resourceType: 'customer', resourceId: customerId),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.customer});
  final Customer customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = customer;
    final role = ref.watch(sessionProvider).value?.role;
    final isSales = role?.isSalesFunnel ?? false;
    final canService = role != null && (role.isSupport || role.isServiceManager || role == Role.admin);
    final rows = <(IconData, String, String)>[
      if ((c.code ?? '').isNotEmpty) (LucideIcons.hash, 'Code', c.code!),
      if ((c.phone ?? '').isNotEmpty) (LucideIcons.phone, 'Phone', c.phone!),
      if ((c.email ?? '').isNotEmpty) (LucideIcons.mail, 'Email', c.email!),
      if ((c.siteAddress ?? '').isNotEmpty) (LucideIcons.mapPin, 'Site address', c.siteAddress!),
      if ((c.billingAddress ?? '').isNotEmpty) (LucideIcons.receipt, 'Billing address', c.billingAddress!),
      if ((c.gstin ?? '').isNotEmpty) (LucideIcons.badgeInfo, 'GSTIN', c.gstin!),
      if ((c.state ?? '').isNotEmpty) (LucideIcons.map, 'State', c.state!),
      if (c.createdAt != null) (LucideIcons.calendar, 'Customer since', formatDate(c.createdAt!)),
    ];
    return ListView(
      padding: kListPadding,
      children: [
        if (isSales)
          SizedBox(
            width: double.infinity,
            child: PrimaryButton(
              label: 'New order',
              icon: LucideIcons.plus,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => CustomerOrderScreen(customer: c),
              )),
            ),
          ),
        if (canService) ...[
          if (isSales) const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: AppButton.outline(
              label: 'New service request',
              icon: LucideIcons.wrench,
              expand: true,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ServiceCreateScreen(customer: c),
              )),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (rows.isEmpty)
          AppCard(child: Text('No additional details.', style: TextStyle(color: mutedColor(context))))
        else
          AppCard(
            child: Column(children: [
              for (var i = 0; i < rows.length; i++)
                DetailRow(icon: rows[i].$1, label: rows[i].$2, value: rows[i].$3, last: i == rows.length - 1),
            ]),
          ),
        if ((c.notes ?? '').isNotEmpty) ...[
          const SizedBox(height: 12),
          AppCard(child: Text(c.notes!, style: TextStyle(color: mutedColor(context)))),
        ],
      ],
    );
  }
}

Widget _tabList<T>(
  BuildContext context,
  AsyncValue<List<T>> async,
  VoidCallback onRetry,
  String empty,
  Widget Function(T) tile,
) {
  return async.when(
    loading: () => const LoadingView(),
    error: (e, _) => ErrorRetry(message: 'Could not load', onRetry: onRetry),
    data: (list) {
      if (list.isEmpty) {
        return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(empty, style: TextStyle(color: mutedColor(context)))));
      }
      return ListView(padding: kListPadding, children: [for (final x in list) tile(x)]);
    },
  );
}

class _OrdersTab extends ConsumerWidget {
  const _OrdersTab({required this.customerId});
  final String customerId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerOrdersProvider(customerId));
    return _tabList(context, async, () => ref.invalidate(customerOrdersProvider(customerId)), 'No orders yet.', (o) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => context.push('/orders/${o.id}'),
        child: Row(children: [
          Icon(LucideIcons.shoppingCart, size: 18, color: mutedColor(context)),
          const SizedBox(width: 10),
          Expanded(child: Text(o.orderNumber, style: const TextStyle(fontWeight: FontWeight.w600))),
          Text(formatMoney(o.totalAmount), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(width: 6),
          Icon(LucideIcons.chevronRight, size: 16, color: mutedColor(context)),
        ]),
      ),
    ));
  }
}

class _InvoicesTab extends ConsumerWidget {
  const _InvoicesTab({required this.customerId});
  final String customerId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerInvoicesProvider(customerId));
    return _tabList(context, async, () => ref.invalidate(customerInvoicesProvider(customerId)), 'No invoices yet.', (inv) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Row(children: [
          Icon(LucideIcons.fileText, size: 18, color: mutedColor(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(inv.invoiceNumber, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(formatMoney(inv.total), style: AppText.small(context)),
            ]),
          ),
          IconButton(
            tooltip: 'PDF',
            icon: const Icon(LucideIcons.download, size: 18),
            onPressed: () => openInvoicePdf(context, ref, invoiceId: inv.id, number: inv.invoiceNumber),
          ),
          _LinkButton(onTap: () async {
            try {
              final url = await ref.read(invoicesRepositoryProvider).link(inv.id);
              if (context.mounted) {
                showLinkDialog(context, url,
                    onShare: (channels) => ref.read(invoicesRepositoryProvider).share(inv.id, channels));
              }
            } on ApiError catch (e) {
              _toast(context, e.message);
            }
          }),
        ]),
      ),
    ));
  }
}

class _WarrantiesTab extends ConsumerWidget {
  const _WarrantiesTab({required this.customerId});
  final String customerId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerWarrantiesProvider(customerId));
    final canSellExt = ref.watch(sessionProvider).value?.role.canSellWarrantyExtension ?? false;
    final list = _tabList(context, async, () => ref.invalidate(customerWarrantiesProvider(customerId)), 'No warranties yet.', (w) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Row(children: [
          Icon(LucideIcons.shieldCheck, size: 18,
              color: w.isActive ? AppStatus.foreground(StatusTone.success, Theme.of(context).brightness == Brightness.dark) : mutedColor(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.productName ?? 'Product', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${w.totalMonths} mo${(w.ups4meSerial ?? '').isNotEmpty ? ' · ${w.ups4meSerial}' : ''}', style: AppText.small(context)),
            ]),
          ),
          IconButton(
            tooltip: 'Certificate',
            icon: const Icon(LucideIcons.download, size: 18),
            onPressed: () async {
              try {
                final bytes = await ref.read(warrantiesRepositoryProvider).certificate(w.id);
                if (context.mounted) await openPdfBytes(context, bytes, 'warranty-${w.id.substring(0, 6)}');
              } on ApiError catch (e) {
                _toast(context, e.message);
              }
            },
          ),
          _LinkButton(onTap: () async {
            try {
              final url = await ref.read(warrantiesRepositoryProvider).certificateLink(w.id);
              if (context.mounted) {
                showLinkDialog(context, url,
                    onShare: (channels) =>
                        ref.read(warrantiesRepositoryProvider).certificateShare(w.id, channels));
              }
            } on ApiError catch (e) {
              _toast(context, e.message);
            }
          }),
        ]),
      ),
    ));
    if (!canSellExt) return list;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SizedBox(
            width: double.infinity,
            child: AppButton.outline(
              label: 'Sell extended warranty',
              icon: LucideIcons.shieldCheck,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => SellExtendedWarrantyScreen(customerId: customerId),
              )),
            ),
          ),
        ),
        Expanded(child: list),
      ],
    );
  }
}

class _AmcTab extends ConsumerWidget {
  const _AmcTab({required this.customerId});
  final String customerId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerAmcProvider(customerId));
    return _tabList(context, async, () => ref.invalidate(customerAmcProvider(customerId)), 'No AMC contracts yet.', (a) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => context.push('/amc/${a.id}'),
        child: Row(children: [
          Icon(LucideIcons.calendarCheck, size: 18, color: mutedColor(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.contractNumber, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${a.planLabel} · ${a.visitsRemaining} visits left', style: AppText.small(context)),
            ]),
          ),
          StatusPill(label: a.status.label, tone: a.status.tone),
        ]),
      ),
    ));
  }
}

class _ProductsTab extends ConsumerWidget {
  const _ProductsTab({required this.customerId});
  final String customerId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerProductsProvider(customerId));
    return _tabList(context, async, () => ref.invalidate(customerProductsProvider(customerId)), 'No products yet.', (p) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Icon(LucideIcons.package, size: 18, color: mutedColor(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p.productName}${p.quantity > 1 ? ' ×${p.quantity}' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (p.ups4meSerials.isNotEmpty)
                Text('UPS4ME: ${p.ups4meSerials.join(', ')}', style: AppText.small(context)),
              if (p.vendorSerials.isNotEmpty)
                Text('Vendor: ${p.vendorSerials.join(', ')}', style: AppText.small(context)),
              Text([p.orderNumber, p.invoiceNumber].where((v) => (v ?? '').isNotEmpty).join(' · '),
                  style: AppText.small(context)),
            ]),
          ),
        ]),
      ),
    ));
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Share link',
        icon: const Icon(LucideIcons.link, size: 18),
        onPressed: onTap,
      );
}

void _toast(BuildContext context, String m) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));
}
