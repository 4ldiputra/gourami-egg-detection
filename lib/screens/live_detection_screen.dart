import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import '../services/detection_service.dart';
import '../models/detection_result.dart';
import '../widgets/detection_overlay.dart';

class LiveDetectionScreen extends StatefulWidget {
  const LiveDetectionScreen({super.key});

  @override
  State<LiveDetectionScreen> createState() => _LiveDetectionScreenState();
}

class _LiveDetectionScreenState extends State<LiveDetectionScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _isDetectionRunning = false;
  bool _isProcessingFrame = false;
  
  // Detection results
  List<DetectionBox> _currentDetections = [];
  int _totalDetectedEggs = 0;
  int _frameCount = 0;
  double _fps = 0.0;
  DateTime _lastFpsUpdate = DateTime.now();

  // Animation controllers
  late AnimationController _pulseAnimationController;
  late Animation<double> _pulseAnimation;

  // Settings - Optimized untuk HP kentang
  bool _showOverlay = true;
  bool _showStats = false;
  double _detectionInterval = 1500; // Interval lebih lambat untuk HP kentang
  DateTime _lastDetection = DateTime.now();
  
  // Performance optimizations - ENHANCED
  int _skipFrameCount = 0;
  static const int _frameSkipInterval = 5; // Skip lebih banyak frame (proses 1 dari 5 frame)
  Uint8List? _reusableBuffer;
  
  // Image quality settings
  static const int _targetImageSize = 224; // Ukuran lebih besar untuk kualitas lebih baik
  static const int _jpegQuality = 75; // Kualitas JPEG lebih tinggi
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeAnimations();
    _initializeCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    
    if (_cameraController?.value.isInitialized != true) return;
    
    if (state == AppLifecycleState.inactive) {
      _cameraController?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initializeCamera();
    }
  }

  void _initializeAnimations() {
    _pulseAnimationController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(
      begin: 0.95,
      end: 1.05,
    ).animate(CurvedAnimation(
      parent: _pulseAnimationController,
      curve: Curves.easeInOut,
    ));

    _pulseAnimationController.repeat(reverse: true);
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras!.isNotEmpty) {
        // OPTIMASI: Gunakan medium untuk keseimbangan kualitas & performa
        _cameraController = CameraController(
          _cameras![0],
          ResolutionPreset.medium, // UPGRADE: medium untuk lebih jernih
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420, // Efisien untuk konversi
        );

        await _cameraController!.initialize();
        
        // OPTIMASI: Auto focus untuk gambar lebih tajam
        try {
          await _cameraController!.setFocusMode(FocusMode.auto);
          await _cameraController!.setExposureMode(ExposureMode.auto);
          
          // Set flash mode off untuk performa
          await _cameraController!.setFlashMode(FlashMode.off);
        } catch (e) {
          print('Failed to set camera modes: $e');
        }

        if (mounted) {
          setState(() {
            _isCameraInitialized = true;
          });
        }
      }
    } catch (e) {
      print('Camera initialization error: $e');
      _showErrorSnackbar('Gagal menginisialisasi kamera: $e');
    }
  }

  Future<void> _startLiveDetection() async {
    if (!_isCameraInitialized || _isDetectionRunning) return;

    setState(() {
      _isDetectionRunning = true;
      _totalDetectedEggs = 0;
      _frameCount = 0;
      _skipFrameCount = 0;
    });

    _reusableBuffer = null;

    // Start streaming
    await _cameraController!.startImageStream(_processImageOptimized);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Live detection dimulai'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _stopLiveDetection() async {
    if (!_isDetectionRunning) return;

    setState(() {
      _isDetectionRunning = false;
      _isProcessingFrame = false;
    });

    try {
      await _cameraController!.stopImageStream();
    } catch (e) {
      print('Error stopping image stream: $e');
    }

    setState(() {
      _currentDetections.clear();
      _reusableBuffer = null;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Live detection dihentikan'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _processImageOptimized(CameraImage image) async {
    // OPTIMASI: Skip lebih banyak frame untuk HP kentang
    _skipFrameCount++;
    if (_skipFrameCount % _frameSkipInterval != 0) {
      return;
    }

    if (_isProcessingFrame) return;

    final now = DateTime.now();
    if (now.difference(_lastDetection).inMilliseconds < _detectionInterval) {
      return;
    }

    _lastDetection = now;
    _isProcessingFrame = true;

    try {
      // Konversi dengan kualitas lebih baik
      final processedImage = await _convertAndResizeImageOptimized(image);
      if (processedImage == null) {
        _isProcessingFrame = false;
        return;
      }

      // Deteksi
      final detections = await _detectObjectsFromBytes(processedImage);

      // Scale detections
      final scaledDetections = _scaleDetections(
        detections,
        _targetImageSize,
        _targetImageSize,
        _cameraController!.value.previewSize!.width,
        _cameraController!.value.previewSize!.height,
      );

      // Update UI hanya jika ada perubahan signifikan
      if (mounted) {
        final hasSignificantChange = 
            _currentDetections.length != scaledDetections.length ||
            (_currentDetections.isEmpty && scaledDetections.isNotEmpty);
            
        if (hasSignificantChange) {
          setState(() {
            _currentDetections = scaledDetections;
            _totalDetectedEggs = scaledDetections.length;
            _frameCount++;
          });
        } else {
          _currentDetections = scaledDetections;
          _totalDetectedEggs = scaledDetections.length;
          _frameCount++;
        }
      }

      // Update FPS setiap 10 frame
      if (_frameCount % 10 == 0) {
        _updateFPS();
      }
    } catch (e) {
      print('Detection error: $e');
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<Uint8List?> _convertAndResizeImageOptimized(CameraImage cameraImage) async {
    try {
      if (cameraImage.format.group != ImageFormatGroup.yuv420) {
        return null;
      }

      final int width = cameraImage.width;
      final int height = cameraImage.height;
      
      // OPTIMASI: Buat buffer dengan ukuran lebih besar untuk kualitas lebih baik
      final expectedBufferSize = _targetImageSize * _targetImageSize * 3;
      if (_reusableBuffer == null || _reusableBuffer!.length != expectedBufferSize) {
        _reusableBuffer = Uint8List(expectedBufferSize);
      }

      // OPTIMASI: Bilinear interpolation untuk kualitas lebih baik
      final scaleX = width / _targetImageSize;
      final scaleY = height / _targetImageSize;
      
      int bufferIndex = 0;
      for (int y = 0; y < _targetImageSize; y++) {
        for (int x = 0; x < _targetImageSize; x++) {
          // Nearest neighbor sampling (cepat tapi tetap bagus)
          final sourceX = (x * scaleX).round().clamp(0, width - 1);
          final sourceY = (y * scaleY).round().clamp(0, height - 1);
          
          final yIndex = sourceY * cameraImage.planes[0].bytesPerRow + sourceX;
          
          // OPTIMASI: Handle UV plane dengan benar
          final uvRowStride = cameraImage.planes[1].bytesPerRow;
          final uvPixelStride = cameraImage.planes[1].bytesPerPixel ?? 1;
          final uvIndex = (sourceY ~/ 2) * uvRowStride + (sourceX ~/ 2) * uvPixelStride;

          // Ambil nilai YUV
          final yValue = cameraImage.planes[0].bytes[yIndex];
          final uValue = cameraImage.planes[1].bytes[uvIndex];
          final vValue = cameraImage.planes[2].bytes[uvIndex];

          // OPTIMASI: Konversi YUV ke RGB dengan rumus yang lebih akurat
          final int y1 = yValue;
          final int u = uValue - 128;
          final int v = vValue - 128;

          int r = (y1 + (1.370705 * v)).round().clamp(0, 255);
          int g = (y1 - (0.337633 * u) - (0.698001 * v)).round().clamp(0, 255);
          int b = (y1 + (1.732446 * u)).round().clamp(0, 255);

          _reusableBuffer![bufferIndex] = r;
          _reusableBuffer![bufferIndex + 1] = g;
          _reusableBuffer![bufferIndex + 2] = b;
          bufferIndex += 3;
        }
      }

      // OPTIMASI: Encode dengan kualitas lebih tinggi
      final image = img.Image.fromBytes(
        width: _targetImageSize,
        height: _targetImageSize,
        bytes: _reusableBuffer!.buffer,
        format: img.Format.uint8,
        numChannels: 3,
      );
      
      // UPGRADE: Kualitas JPEG lebih tinggi untuk gambar lebih jernih
      return Uint8List.fromList(img.encodeJpg(image, quality: _jpegQuality));
    } catch (e) {
      print('Error in optimized conversion: $e');
      return null;
    }
  }

  Future<List<DetectionBox>> _detectObjectsFromBytes(Uint8List imageBytes) async {
    try {
      // OPTIMASI: Gunakan cache path untuk mengurangi IO
      final tempFile = File('${Directory.systemTemp.path}/detection_frame.jpg');
      await tempFile.writeAsBytes(imageBytes, flush: false); // flush: false untuk performa

      final detectionService = DetectionService();
      final detections = await detectionService.detectObjects(tempFile.path);

      // Cleanup di background (tidak menunggu)
      tempFile.delete().catchError((_) => null);

      return detections;
    } catch (e) {
      print('Detection service error: $e');
      return [];
    }
  }

  List<DetectionBox> _scaleDetections(
    List<DetectionBox> detections,
    int originalWidth,
    int originalHeight,
    double targetWidth,
    double targetHeight,
  ) {
    final scaleX = targetWidth / originalWidth;
    final scaleY = targetHeight / originalHeight;

    return detections.map((detection) {
      return DetectionBox(
        x: detection.x * scaleX,
        y: detection.y * scaleY,
        width: detection.width * scaleX,
        height: detection.height * scaleY,
        confidence: detection.confidence,
      );
    }).toList();
  }

  void _updateFPS() {
    final now = DateTime.now();
    final timeDiff = now.difference(_lastFpsUpdate).inMilliseconds;
    
    if (timeDiff >= 1000) {
      if (mounted) {
        setState(() {
          _fps = _frameCount / (timeDiff / 1000);
        });
      }
      _frameCount = 0;
      _lastFpsUpdate = now;
    }
  }

  void _toggleDetection() {
    HapticFeedback.selectionClick();
    if (_isDetectionRunning) {
      _stopLiveDetection();
    } else {
      _startLiveDetection();
    }
  }

  void _toggleOverlay() {
    setState(() {
      _showOverlay = !_showOverlay;
    });
    HapticFeedback.selectionClick();
  }

  void _toggleStats() {
    setState(() {
      _showStats = !_showStats;
    });
  }

  void _adjustDetectionSpeed(double value) {
    setState(() {
      _detectionInterval = value;
    });
  }

  Future<void> _switchCamera() async {
    if (_cameras == null || _cameras!.length <= 1) return;

    final wasRunning = _isDetectionRunning;
    
    if (wasRunning) {
      await _stopLiveDetection();
    }

    try {
      final currentCameraIndex = _cameras!.indexOf(_cameraController!.description);
      final nextCameraIndex = (currentCameraIndex + 1) % _cameras!.length;

      await _cameraController!.dispose();

      _cameraController = CameraController(
        _cameras![nextCameraIndex],
        ResolutionPreset.medium, // Konsisten gunakan medium
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      await _cameraController!.initialize();
      
      // Set auto focus untuk kualitas terbaik
      try {
        await _cameraController!.setFocusMode(FocusMode.auto);
        await _cameraController!.setExposureMode(ExposureMode.auto);
        await _cameraController!.setFlashMode(FlashMode.off);
      } catch (e) {
        print('Failed to set camera modes: $e');
      }
      
      setState(() {});

      if (wasRunning) {
        _startLiveDetection();
      }

      HapticFeedback.selectionClick();
    } catch (e) {
      print('Camera switch error: $e');
      _showErrorSnackbar('Gagal mengganti kamera');
    }
  }

  void _showErrorSnackbar(String message) {
    if (!mounted) return;
    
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

  void _showSettingsDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Live Detection Settings'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile(
                      title: const Text('Show Detection Overlay'),
                      subtitle: const Text('Tampilkan kotak deteksi'),
                      value: _showOverlay,
                      onChanged: (value) {
                        setDialogState(() {
                          _showOverlay = value;
                        });
                        setState(() {
                          _showOverlay = value;
                        });
                      },
                      activeColor: Colors.teal,
                    ),
                    
                    SwitchListTile(
                      title: const Text('Show Statistics'),
                      subtitle: const Text('Tampilkan info FPS dan counter'),
                      value: _showStats,
                      onChanged: (value) {
                        setDialogState(() {
                          _showStats = value;
                        });
                        setState(() {
                          _showStats = value;
                        });
                      },
                      activeColor: Colors.teal,
                    ),
                    
                    const SizedBox(height: 16),
                    
                    Text('Detection Speed: ${(_detectionInterval/1000).toStringAsFixed(1)}s'),
                    Slider(
                      value: _detectionInterval,
                      min: 1000, // Minimum 1 detik untuk HP kentang
                      max: 3000,
                      divisions: 8,
                      onChanged: (value) {
                        setDialogState(() {
                          _detectionInterval = value;
                        });
                        _adjustDetectionSpeed(value);
                      },
                      activeColor: Colors.teal,
                    ),
                    const Text('Faster ← → Slower', style: TextStyle(fontSize: 12)),
                    
                    const Divider(),
                    const Text(
                      'Optimized untuk HP Kentang\nInterval 1.5-2s direkomendasikan',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Live Detection'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _showSettingsDialog,
            icon: const Icon(Icons.settings),
          ),
        ],
      ),
      body: _isCameraInitialized
          ? _buildCameraView()
          : _buildLoadingView(),
    );
  }

  Widget _buildLoadingView() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            color: Colors.teal,
            strokeWidth: 3,
          ),
          SizedBox(height: 16),
          Text(
            'Memuat kamera...',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraView() {
    return Stack(
      children: [
        // Camera preview - OPTIMASI: Margin lebih kecil
        Positioned.fill(
          child: Container(
            margin: const EdgeInsets.all(4), // Margin lebih kecil
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8), // Border radius lebih kecil
              child: CameraPreview(_cameraController!),
            ),
          ),
        ),

        // Detection overlay - OPTIMASI: RepaintBoundary untuk performa
        if (_showOverlay && _currentDetections.isNotEmpty)
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(4),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: DetectionOverlay(
                    detections: _currentDetections,
                    imageSize: Size(
                      _cameraController!.value.previewSize!.height,
                      _cameraController!.value.previewSize!.width,
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Live counter - OPTIMASI: Animasi lebih ringan
        if (_isDetectionRunning)
          Positioned(
            top: 16,
            left: 16,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _pulseAnimation.value,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.85),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withOpacity(0.3),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.remove_red_eye, color: Colors.white, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            'LIVE: $_totalDetectedEggs telur',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

        // Stats overlay
        if (_showStats)
          Positioned(
            top: 16,
            right: 16,
            child: RepaintBoundary(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.65),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'FPS: ${_fps.toStringAsFixed(1)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      'Interval: ${(_detectionInterval/1000).toStringAsFixed(1)}s',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Control buttons
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withOpacity(0.7),
                  Colors.transparent,
                ],
              ),
            ),
            child: SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Switch camera
                  _buildControlButton(
                    onTap: _switchCamera,
                    icon: Icons.switch_camera,
                    isEnabled: (_cameras?.length ?? 0) > 1,
                  ),

                  // Main control button
                  GestureDetector(
                    onTap: _toggleDetection,
                    child: Container(
                      width: 70,
                      height: 70,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        color: _isDetectionRunning ? Colors.red : Colors.teal,
                        boxShadow: [
                          BoxShadow(
                            color: (_isDetectionRunning ? Colors.red : Colors.teal)
                                .withOpacity(0.3),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: Icon(
                        _isDetectionRunning ? Icons.stop : Icons.play_arrow,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),

                  // Toggle overlay
                  _buildControlButton(
                    onTap: _toggleOverlay,
                    icon: _showOverlay ? Icons.visibility : Icons.visibility_off,
                    isEnabled: true,
                  ),
                ],
              ),
            ),
          ),
        ),

        // Processing indicator - OPTIMASI: Lebih kecil dan ringan
        if (_isProcessingFrame)
          Positioned(
            bottom: 110,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Processing...',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Status overlay
        if (!_isDetectionRunning && _currentDetections.isEmpty)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: true,
              child: Container(
                color: Colors.black.withOpacity(0.25),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.15),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.play_circle_outline,
                          size: 50,
                          color: Colors.teal,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Live Detection Ready',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tekan tombol play untuk memulai\ndeteksi real-time',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey[600],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildControlButton({
    required VoidCallback? onTap,
    required IconData icon,
    required bool isEnabled,
  }) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withOpacity(0.4),
        border: Border.all(
          color: isEnabled ? Colors.white : Colors.grey,
          width: 2,
        ),
      ),
      child: IconButton(
        onPressed: isEnabled ? onTap : null,
        icon: Icon(
          icon,
          color: isEnabled ? Colors.white : Colors.grey,
          size: 26,
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopLiveDetection();
    _cameraController?.dispose();
    _pulseAnimationController.dispose();
    _reusableBuffer = null;
    super.dispose();
  }
}