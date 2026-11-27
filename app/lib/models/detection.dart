/// One person-detection event: a photo plus metadata, served by our own
/// small server (see visitor_server/) as plain JSON — the ESP32 posts the
/// photo there directly, and the app fetches the list over HTTP.
class Detection {
  final String id;
  final String? photoUrl;
  final DateTime timestamp;
  final double confidence; // 0.0 - 1.0
  final bool isManual;
  final String deviceId;

  Detection({
    required this.id,
    this.photoUrl,
    required this.timestamp,
    required this.confidence,
    required this.isManual,
    required this.deviceId,
  });

  bool get hasPhoto => photoUrl != null && photoUrl!.isNotEmpty;

  factory Detection.fromJson(Map<String, dynamic> json) {
    return Detection(
      id: json['id']?.toString() ?? '',
      photoUrl: json['photoUrl'] as String?,
      timestamp: (DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0))
          .toLocal(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      isManual: json['isManual'] == true,
      deviceId: json['deviceId']?.toString() ?? 'esp32-cam',
    );
  }
}
