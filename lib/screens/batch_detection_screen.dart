import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../services/detection_service.dart';
import '../services/database_service.dart';
import '../models/detection_result.dart';

class BatchDetectionScreen extends StatefulWidget {
  const BatchDetectionScreen({super.key});

  @override
  State<BatchDetectionScreen> createState() => _BatchDetectionScreenState();
}

class _BatchDetectionScreenState extends State<BatchDetectionScreen> {
  final ImagePicker _picker = ImagePicker();
  List<File> _selectedImages = [];
  List<BatchDetectionResult> _detectionResults = [];
  bool _isProcessing = false;
  int _currentProcessingIndex = 0;
  String _currentSessionId = '';

  double _progressValue = 0.0;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
    _currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
  }

  Future<void> _selectImages() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage();

      if (images.isNotEmpty) {
        setState(() {
          _selectedImages = images.map((xFile) => File(xFile.path)).toList();
          _detectionResults.clear();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${images.length} gambar dipilih'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      _showErrorSnackbar('Error memilih gambar: $e');
    }
  }

  Future<void> _selectFromCamera() async {
    try {
      final XFile? image = await _picker.pickImage(source: ImageSource.camera);

      if (image != null) {
        setState(() {
          _selectedImages.add(File(image.path));
          _detectionResults.clear();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gambar dari kamera ditambahkan'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      _showErrorSnackbar('Error mengambil gambar: $e');
    }
  }

  Future<void> _processBatch() async {
    if (_selectedImages.isEmpty) {
      _showErrorSnackbar('Pilih gambar terlebih dahulu');
      return;
    }

    setState(() {
      _isProcessing = true;
      _currentProcessingIndex = 0;
      _progressValue = 0.0;
      _detectionResults.clear();
      _statusMessage = 'Memulai deteksi batch...';
    });

    final detectionService = DetectionService();
    final appDir = await getApplicationDocumentsDirectory();
    final imageDirPath = '${appDir.path}/images';
    final Directory imageDir = Directory(imageDirPath);

    if (!await imageDir.exists()) {
      await imageDir.create(recursive: true);
    }

    try {
      for (int i = 0; i < _selectedImages.length; i++) {
        setState(() {
          _currentProcessingIndex = i;
          _progressValue = (i + 1) / _selectedImages.length;
          _statusMessage = 'Memproses gambar ${i + 1} dari ${_selectedImages.length}...';
        });

        final originalImage = _selectedImages[i];
        final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
        final resultImagePath = '$imageDirPath/batch_result_${timestamp}_$i.jpg';

        // Copy image to permanent location first
        final permanentImagePath = '$imageDirPath/batch_original_${timestamp}_$i.jpg';
        await originalImage.copy(permanentImagePath);

        // Detect and save with visualization
        final String savedImageWithVisualization =
            await detectionService.detectObjectsAndSaveWithVisualization(
          permanentImagePath,
          resultImagePath,
        );

        // Get detection count
        final List<DetectionBox> detections =
            await detectionService.detectObjects(permanentImagePath);

        // Save to database
        final detectionResult = DetectionResult(
          eggCount: detections.length,
          imagePath: savedImageWithVisualization,
          timestamp: DateTime.now(),
          sessionId: _currentSessionId,
        );

        await DatabaseService.instance.createDetectionResult(detectionResult);

        // Add to batch results
        final batchResult = BatchDetectionResult(
          originalImagePath: permanentImagePath,
          resultImagePath: savedImageWithVisualization,
          eggCount: detections.length,
          detections: detections,
          timestamp: DateTime.now(),
        );

        setState(() {
          _detectionResults.add(batchResult);
        });

        // Delete original temporary file
        if (await File(permanentImagePath).exists()) {
          await File(permanentImagePath).delete();
        }

        // Small delay for UI update
        await Future.delayed(const Duration(milliseconds: 100));
      }

      setState(() {
        _isProcessing = false;
        _statusMessage = 'Deteksi batch selesai!';
      });

      _showBatchCompleteDialog();
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _statusMessage = 'Error: $e';
      });

      _showErrorSnackbar('Error saat deteksi batch: $e');
    }
  }

  void _showBatchCompleteDialog() {
    final totalEggs = _detectionResults.fold(0, (sum, result) => sum + result.eggCount);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green),
              SizedBox(width: 4),
              Text('Batch Detection Selesai'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${_selectedImages.length} gambar diproses'),
              const SizedBox(height: 8),
              Text('Total telur terdeteksi: $totalEggs'),
              const SizedBox(height: 8),
              Text(
                'Rata-rata per gambar: ${(totalEggs / _selectedImages.length).toStringAsFixed(1)}',
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          actions: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    _resetBatch();
                  },
                  child: const Text('Proses Baru'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).pop(); // Back to home
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                  child: const Text('Selesai', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  void _resetBatch() {
    setState(() {
      _selectedImages.clear();
      _detectionResults.clear();
      _progressValue = 0.0;
      _currentProcessingIndex = 0;
      _statusMessage = '';
      _currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    });
  }

  void _removeImage(int index) {
    setState(() {
      _selectedImages.removeAt(index);
      if (_detectionResults.length > index) {
        _detectionResults.removeAt(index);
      }
    });
  }

  void _showImagePreview(File imageFile) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBar(
                  title: const Text('Preview'),
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Expanded(
                  child: Image.file(
                    imageFile,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Batch Detection'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          if (_selectedImages.isNotEmpty && !_isProcessing)
            IconButton(
              onPressed: _resetBatch,
              icon: const Icon(Icons.clear_all),
              tooltip: 'Clear All',
            ),
        ],
      ),
      body: Column(
        children: [
          // Control Panel
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Column(
              children: [
                // Selection Buttons
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isProcessing ? null : _selectImages,
                        icon: const Icon(Icons.photo_library),
                        label: const Text('Pilih dari Gallery'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isProcessing ? null : _selectFromCamera,
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('Dari Kamera'),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.teal),
                          foregroundColor: Colors.teal,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Process Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _selectedImages.isEmpty || _isProcessing
                        ? null
                        : _processBatch,
                    icon: _isProcessing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Icon(Icons.play_arrow),
                    label: Text(_isProcessing ? 'Memproses...' : 'Mulai Deteksi Batch'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),

                // Progress Indicator
                if (_isProcessing) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: _progressValue,
                    backgroundColor: Colors.grey[300],
                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.teal),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage,
                    style: const TextStyle(fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                ],

                // Summary
                if (_selectedImages.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.teal.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            Text(
                              '${_selectedImages.length}',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.teal,
                              ),
                            ),
                            const Text('Gambar'),
                          ],
                        ),
                        if (_detectionResults.isNotEmpty)
                          Column(
                            children: [
                              Text(
                                '${_detectionResults.fold(0, (sum, r) => sum + r.eggCount)}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange,
                                ),
                              ),
                              const Text('Total Telur'),
                            ],
                          ),
                        if (_detectionResults.isNotEmpty)
                          Column(
                            children: [
                              Text(
                                '${(_detectionResults.fold(0, (sum, r) => sum + r.eggCount) / _detectionResults.length).toStringAsFixed(1)}',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                              const Text('Rata-rata'),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Image Grid
          Expanded(
            child: _selectedImages.isEmpty ? _buildEmptyState() : _buildImageGrid(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 80,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            'Belum ada gambar dipilih',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Pilih gambar dari gallery atau ambil dari kamera',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildImageGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.0,
      ),
      itemCount: _selectedImages.length,
      itemBuilder: (context, index) {
        final image = _selectedImages[index];
        final result =
            index < _detectionResults.length ? _detectionResults[index] : null;
        final isProcessed = result != null;
        final isCurrentlyProcessing = _isProcessing && index == _currentProcessingIndex;

        return Card(
          child: Stack(
            children: [
              // Image
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => _showImagePreview(image),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      image,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),

              // Processing overlay
              if (isCurrentlyProcessing)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Processing...',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // Result overlay
              if (isProcessed)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${result.eggCount} telur',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),

              // Remove button
              if (!_isProcessing)
                Positioned(
                  top: 8,
                  right: 8,
                  child: GestureDetector(
                    onTap: () => _removeImage(index),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class BatchDetectionResult {
  final String originalImagePath;
  final String resultImagePath;
  final int eggCount;
  final List<DetectionBox> detections;
  final DateTime timestamp;

  BatchDetectionResult({
    required this.originalImagePath,
    required this.resultImagePath,
    required this.eggCount,
    required this.detections,
    required this.timestamp,
  });
}
