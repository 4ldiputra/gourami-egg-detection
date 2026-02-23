class DetectionResult {
  final int? id;
  final int eggCount;
  final String imagePath;
  final DateTime timestamp;
  final String sessionId;

  DetectionResult({
    this.id,
    required this.eggCount,
    required this.imagePath,
    required this.timestamp,
    required this.sessionId,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'eggCount': eggCount,
      'imagePath': imagePath,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'sessionId': sessionId,
    };
  }

  factory DetectionResult.fromMap(Map<String, dynamic> map) {
    return DetectionResult(
      id: map['id']?.toInt(),
      eggCount: map['eggCount']?.toInt() ?? 0,
      imagePath: map['imagePath'] ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp']),
      sessionId: map['sessionId'] ?? '',
    );
  }
}

class DetectionBox {
  final double x;
  final double y;
  final double width;
  final double height;
  final double confidence;

  DetectionBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.confidence,
  });
}