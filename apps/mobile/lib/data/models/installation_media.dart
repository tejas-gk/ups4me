/// A site photo or customer signature on an installation job (mirrors
/// backend `InstallationMediaOut`). The binary is fetched separately.
class InstallationMedia {
  const InstallationMedia({
    required this.id,
    required this.jobId,
    required this.kind,
    required this.contentType,
    this.caption,
    this.createdAt,
  });

  final String id;
  final String jobId;
  final String kind; // 'photo' | 'signature'
  final String contentType;
  final String? caption;
  final DateTime? createdAt;

  bool get isSignature => kind == 'signature';

  factory InstallationMedia.fromJson(Map<String, dynamic> j) => InstallationMedia(
        id: j['id'] as String,
        jobId: j['installation_job_id'] as String,
        kind: (j['kind'] as String?) ?? 'photo',
        contentType: (j['content_type'] as String?) ?? 'image/png',
        caption: j['caption'] as String?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? ''),
      );
}
