import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Local, crash-safe draft for serials being entered before submission (e.g. the
/// procurement obtain wizard). Keyed by an owner id (PO id) so an accidentally
/// closed app never loses partly-entered serials. Slot index → {ups, vendor}.
class SerialDraft {
  static Future<File> _file(String key) async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/serial_draft_$key.json');
  }

  static Future<Map<String, Map<String, String>>> load(String key) async {
    try {
      final f = await _file(key);
      if (!await f.exists()) return {};
      final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      return {
        for (final e in raw.entries)
          e.key: {
            'ups': (e.value as Map)['ups']?.toString() ?? '',
            'vendor': (e.value as Map)['vendor']?.toString() ?? '',
          }
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(String key, Map<String, Map<String, String>> data) async {
    try {
      final f = await _file(key);
      await f.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // Best-effort: a failed local save must never block the flow.
    }
  }

  static Future<void> clear(String key) async {
    try {
      final f = await _file(key);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
