import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../core/network/api_error.dart';

/// Cache raw PDF bytes to a temp file and open them with the OS viewer.
Future<void> openPdfBytes(BuildContext context, List<int> bytes, String name) async {
  try {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name.pdf');
    await file.writeAsBytes(bytes, flush: true);
    final result = await OpenFilex.open(file.path, type: 'application/pdf');
    if (result.type != ResultType.done && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not open PDF: ${result.message}')));
    }
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Could not open PDF: $e')));
  }
}

/// Fetch the invoice PDF (authenticated via the shared Dio), cache it to a temp
/// file, and open it with the OS viewer.
Future<void> openInvoicePdf(
  BuildContext context,
  WidgetRef ref, {
  required String invoiceId,
  required String number,
}) async {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Preparing PDF…')));
  try {
    final bytes = await ref.read(invoicesRepositoryProvider).pdf(invoiceId);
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
