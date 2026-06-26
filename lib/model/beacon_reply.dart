/// Parsed response from the gray-flow beacon endpoint.
class BeaconReply {
  final bool approved;
  final String? portalUrl;
  final int? expiresAt;
  final String? note;
  final String? errorReason;

  const BeaconReply({
    required this.approved,
    this.portalUrl,
    this.expiresAt,
    this.note,
    this.errorReason,
  });

  bool get hasUrl => portalUrl != null && portalUrl!.isNotEmpty;

  factory BeaconReply.parse(Map<String, dynamic> raw) {
    return BeaconReply(
      approved: raw['ok'] == true,
      portalUrl: raw['url'] as String?,
      expiresAt: raw['expires'] as int?,
      note: raw['message'] as String?,
    );
  }

  factory BeaconReply.failure(String reason) =>
      BeaconReply(approved: false, errorReason: reason);
}
