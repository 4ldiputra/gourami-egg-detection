import 'dart:typed_data';
import 'dart:io';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import '../models/detection_result.dart';

class DetectionService {
  static final DetectionService _instance = DetectionService._internal();
  factory DetectionService() => _instance;
  DetectionService._internal();

  Interpreter? _interpreter;
  bool _isInitialized = false;

  static const int INPUT_SIZE = 640;
  static const double CONFIDENCE_THRESHOLD = 0.25;
  static const double IOU_THRESHOLD = 0.45;

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      _interpreter = await Interpreter.fromAsset('assets/best_float32.tflite');
      _isInitialized = true;
      print('YOLOv11 model loaded successfully');
    } catch (e) {
      print('Error loading model: $e');
      throw Exception('Failed to load detection model: $e');
    }
  }

  // Fungsi asli untuk deteksi tanpa visualisasi
  Future<List<DetectionBox>> detectObjects(String imagePath) async {
    if (!_isInitialized) {
      await initialize();
    }

    try {
      final imageBytes = await File(imagePath).readAsBytes();
      final image = img.decodeImage(imageBytes);
      
      if (image == null) {
        throw Exception('Failed to decode image');
      }

      final resizedImage = img.copyResize(image, width: INPUT_SIZE, height: INPUT_SIZE);
      
      // Prepare input - format Float32 [1, 640, 640, 3]
      final inputBytes = Float32List(1 * INPUT_SIZE * INPUT_SIZE * 3);
      int pixelIndex = 0;
      
      for (int y = 0; y < INPUT_SIZE; y++) {
        for (int x = 0; x < INPUT_SIZE; x++) {
          final pixel = resizedImage.getPixel(x, y);
          inputBytes[pixelIndex++] = pixel.r / 255.0;
          inputBytes[pixelIndex++] = pixel.g / 255.0;
          inputBytes[pixelIndex++] = pixel.b / 255.0;
        }
      }
      
      // Prepare output - format Float32 [1, 5, 8400]
      final outputBytes = Float32List(1 * 5 * 8400);
      
      // Run inference
      _interpreter!.run(inputBytes.buffer.asUint8List(), outputBytes.buffer.asUint8List());
      
      // Process results
      final detections = _processOutput(outputBytes, image.width, image.height);
      
      return detections;
      
    } catch (e) {
      print('Detection error: $e');
      return [];
    }
  }

  // FUNGSI BARU: Deteksi dan langsung save gambar dengan titik merah
  Future<String> detectObjectsAndSaveWithVisualization(String originalImagePath, String outputImagePath) async {
    try {
      print('Starting detection with visualization...');
      
      // 1. Deteksi objek dulu
      final detections = await detectObjects(originalImagePath);
      print('Detected ${detections.length} objects');
      
      // 2. Load gambar asli
      final imageBytes = await File(originalImagePath).readAsBytes();
      final image = img.decodeImage(imageBytes);
      
      if (image == null) {
        throw Exception('Failed to decode image');
      }

      // 3. Gambar bounding boxes
      final imageWithBoxes = _drawBoundingBoxes(image, detections);
      
      // 4. Simpan gambar dengan bounding boxes
      final encodedImage = img.encodeJpg(imageWithBoxes, quality: 85);
      await File(outputImagePath).writeAsBytes(encodedImage);
      
      print('Image with visualization saved to: $outputImagePath');
      return outputImagePath;
      
    } catch (e) {
      print('Error in detectObjectsAndSaveWithVisualization: $e');
      // Jika gagal, copy gambar asli
      await File(originalImagePath).copy(outputImagePath);
      return outputImagePath;
    }
  }

  // Fungsi untuk menggambar kotak merah pada deteksi
  img.Image _drawBoundingBoxes(img.Image image, List<DetectionBox> detections) {
    final imageWithBoxes = img.Image.from(image);
    
    print('Drawing ${detections.length} bounding boxes...');
    
    for (int i = 0; i < detections.length; i++) {
      final detection = detections[i];
      print('Drawing box $i: x=${detection.x}, y=${detection.y}, w=${detection.width}, h=${detection.height}');
      
      final x1 = detection.x.round().clamp(0, imageWithBoxes.width - 1);
      final y1 = detection.y.round().clamp(0, imageWithBoxes.height - 1);
      final x2 = (detection.x + detection.width).round().clamp(0, imageWithBoxes.width - 1);
      final y2 = (detection.y + detection.height).round().clamp(0, imageWithBoxes.height - 1);
      
      // Gambar rectangle dengan warna merah tebal
      _drawThickRectangle(imageWithBoxes, x1, y1, x2, y2);
    }
    
    print('Finished drawing bounding boxes');
    return imageWithBoxes;
  }

  // Fungsi helper untuk menggambar rectangle tebal
  void _drawThickRectangle(img.Image image, int x1, int y1, int x2, int y2) {
    final red = img.ColorRgb8(255, 0, 0);
    final thickness = 4; // Ketebalan garis
    
    // Gambar garis horizontal (atas dan bawah)
    for (int x = x1; x <= x2; x++) {
      for (int t = 0; t < thickness; t++) {
        // Garis atas
        final topY = (y1 + t).clamp(0, image.height - 1);
        image.setPixel(x, topY, red);
        
        // Garis bawah
        final bottomY = (y2 - t).clamp(0, image.height - 1);
        image.setPixel(x, bottomY, red);
      }
    }
    
    // Gambar garis vertikal (kiri dan kanan)
    for (int y = y1; y <= y2; y++) {
      for (int t = 0; t < thickness; t++) {
        // Garis kiri
        final leftX = (x1 + t).clamp(0, image.width - 1);
        image.setPixel(leftX, y, red);
        
        // Garis kanan
        final rightX = (x2 - t).clamp(0, image.width - 1);
        image.setPixel(rightX, y, red);
      }
    }
  }

  List<DetectionBox> _processOutput(Float32List output, int originalWidth, int originalHeight) {
    List<DetectionBox> detections = [];
    
    // YOLOv11 output: [1, 5, 8400] -> reshape to [5, 8400]
    // Index calculation: output[class_idx * 8400 + detection_idx]
    
    for (int i = 0; i < 8400; i++) {
      final centerX = output[0 * 8400 + i];  // center_x
      final centerY = output[1 * 8400 + i];  // center_y  
      final width = output[2 * 8400 + i];    // width
      final height = output[3 * 8400 + i];   // height
      final confidence = output[4 * 8400 + i]; // confidence
      
      if (confidence > CONFIDENCE_THRESHOLD) {
        // Convert to pixel coordinates
        final x = (centerX - width / 2) * originalWidth;
        final y = (centerY - height / 2) * originalHeight;
        final boxWidth = width * originalWidth;
        final boxHeight = height * originalHeight;
        
        detections.add(DetectionBox(
          x: x.clamp(0.0, originalWidth.toDouble()),
          y: y.clamp(0.0, originalHeight.toDouble()),
          width: boxWidth.clamp(0.0, originalWidth - x),
          height: boxHeight.clamp(0.0, originalHeight - y),
          confidence: confidence,
        ));
      }
    }
    
    return _applyNMS(detections);
  }

  List<DetectionBox> _applyNMS(List<DetectionBox> detections) {
    if (detections.isEmpty) return detections;
    
    detections.sort((a, b) => b.confidence.compareTo(a.confidence));
    
    List<DetectionBox> result = [];
    List<bool> suppressed = List.filled(detections.length, false);
    
    for (int i = 0; i < detections.length; i++) {
      if (suppressed[i]) continue;
      
      result.add(detections[i]);
      
      for (int j = i + 1; j < detections.length; j++) {
        if (suppressed[j]) continue;
        
        double iou = _calculateIoU(detections[i], detections[j]);
        if (iou > IOU_THRESHOLD) {
          suppressed[j] = true;
        }
      }
    }
    
    return result;
  }

  double _calculateIoU(DetectionBox box1, DetectionBox box2) {
    final x1 = [box1.x, box2.x].reduce((a, b) => a > b ? a : b);
    final y1 = [box1.y, box2.y].reduce((a, b) => a > b ? a : b);
    final x2 = [box1.x + box1.width, box2.x + box2.width].reduce((a, b) => a < b ? a : b);
    final y2 = [box1.y + box1.height, box2.y + box2.height].reduce((a, b) => a < b ? a : b);
    
    if (x2 <= x1 || y2 <= y1) return 0.0;
    
    final intersection = (x2 - x1) * (y2 - y1);
    final area1 = box1.width * box1.height;
    final area2 = box2.width * box2.height;
    final union = area1 + area2 - intersection;
    
    return intersection / union;
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
  }
}