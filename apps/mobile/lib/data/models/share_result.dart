/// Per-channel result of sending a document to the customer
/// (POST `/…/share` → `{results: [{channel, ok, detail}]}`).
class ShareResult {
  const ShareResult({required this.channel, required this.ok, this.detail});

  final String channel;
  final bool ok;
  final String? detail;

  factory ShareResult.fromJson(Map<String, dynamic> json) => ShareResult(
        channel: json['channel'] as String? ?? '',
        ok: json['ok'] as bool? ?? false,
        detail: json['detail'] as String?,
      );

  /// A human label for the channel (WhatsApp / email).
  String get channelLabel => channel == 'whatsapp' ? 'WhatsApp' : 'email';
}

/// Parse the `{results: [...]}` envelope into a flat list of per-channel results.
List<ShareResult> parseShareResults(Map<String, dynamic> json) => [
      for (final e in (json['results'] as List<dynamic>? ?? const []))
        ShareResult.fromJson(e as Map<String, dynamic>),
    ];
