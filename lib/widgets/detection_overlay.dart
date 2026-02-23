import 'package:flutter/material.dart';
import '../models/detection_result.dart';

class DetectionOverlay extends CustomPainter {
  final List<DetectionBox> detections;
  final Size imageSize;

  DetectionOverlay({
    required this.detections,
    required this.imageSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final borderPaint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.stroke  // pakai stroke biar cuma garis
      ..strokeWidth = 2;              // tebal garis

    for (int i = 0; i < detections.length; i++) {
      final detection = detections[i];

      // scale koordinat ke ukuran canvas
      final scaleX = size.width / imageSize.width;
      final scaleY = size.height / imageSize.height;

      // bounding box sesuai deteksi
      final rect = Rect.fromLTWH(
        detection.x * scaleX,
        detection.y * scaleY,
        detection.width * scaleX,
        detection.height * scaleY,
      );

      // gambar oval (lingkaran merah)
      canvas.drawOval(rect, borderPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
