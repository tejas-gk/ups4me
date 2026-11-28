import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../core/network/api_error.dart';
import '../orders/order_detail_screen.dart' show showLinkDialog;

/// Download the quotation PDF (authenticated), cache to temp, open with the OS viewer.
Future<void> openQuotationPdf(
  BuildContext context,
  WidgetRef ref, {
  required String quoteId,
  required String number,
}) async {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Preparing PDF…')));
  try {
    final bytes = await ref.read(quotationsRepositoryProvider).pdf(quoteId);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$number.pdf');
    await file.writeAsBytes(bytes, flush: true);
    final result = await OpenFilex.open(file.path, type: 'application/pdf');
    if (result.type != ResultType.done && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not open PDF: ${result.message}')));
    }
  } on ApiError catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// Mint a public shareable link and present the document-share popup (copy +
/// send-to-customer over WhatsApp / Email).
Future<void> shareQuotationLink(
  BuildContext context,
  WidgetRef ref, {
  required String quoteId,
}) async {
  try {
    final url = await ref.read(quotationsRepositoryProvider).generateLink(quoteId);
    if (!context.mounted) return;
    showLinkDialog(context, url,
        onShare: (channels) => ref.read(quotationsRepositoryProvider).share(quoteId, channels));
  } on ApiError catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.message)));
  }
}
