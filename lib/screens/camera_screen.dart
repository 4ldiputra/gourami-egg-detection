import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:path_provider/path_provider.dart';
import '../services/detection_service.dart';
import '../services/database_service.dart';
import '../models/detection_result.dart';
import '../widgets/detection_overlay.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> 
    with TickerProviderStateMixin {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _isDetecting = false;
  bool _isCapturing = false;
  
  List<DetectionBox> _currentDetections = [];
  int _sessionTotalEggs = 0;
  String _currentSessionId = '';
  
  // Animation controllers untuk feedback visual
  late AnimationController _successAnimationController;
  late AnimationController _captureAnimationController;
  late Animation<double> _successScaleAnimation;
  late Animation<double> _captureScaleAnimation;
  
  bool _showSuccessOverlay = false;
  String _lastDetectionResult = '';

  @override
  void initState() {
    super.initState();
    _currentSessionId = DateTime.now().millisecondsSinceEpoch.toString();
    
    // Initialize animation controllers
    _successAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    
    _captureAnimationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    
    _successScaleAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _successAnimationController,
      curve: Curves.elasticOut,
    ));
    
    _captureScaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.95,
    ).animate(CurvedAnimation(
      parent: _captureAnimationController,
      curve: Curves.easeInOut,
    ));
    
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras!.isNotEmpty) {
        _cameraController = CameraController(
          _cameras![0],
          ResolutionPreset.high,
          enableAudio: false,
        );
        
        await _cameraController!.initialize();
        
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

  Future<void> _captureAndDetect() async {
    if (!_isCameraInitialized || _isCapturing) return;
    
    // Haptic feedback
    HapticFeedback.mediumImpact();
    
    // Animate capture button
    _captureAnimationController.forward().then((_) {
      _captureAnimationController.reverse();
    });
    
    setState(() {
      _isCapturing = true;
      _isDetecting = true;
      _showSuccessOverlay = false;
    });

    try {
      // Capture image
      final XFile image = await _cameraController!.takePicture();
      
      // Get app directory for saving images
      final Directory appDir = await getApplicationDocumentsDirectory();
      final String imageDirPath = '${appDir.path}/images';
      final Directory imageDir = Directory(imageDirPath);
      
      if (!await imageDir.exists()) {
        await imageDir.create(recursive: true);
      }
      
      // Create unique filename for original and result images
      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String originalImagePath = '$imageDirPath/capture_$timestamp.jpg';
      final String resultImagePath = '$imageDirPath/result_$timestamp.jpg';
      
      // Copy captured image to permanent location (original)
      await File(image.path).copy(originalImagePath);
      
      // Detection and save with visualization
      final DetectionService detectionService = DetectionService();
      
      // Detect and save image with red dots
      final String savedImageWithVisualization = await detectionService.detectObjectsAndSaveWithVisualization(
        originalImagePath,
        resultImagePath,
      );
      
      // Get detection count
      final List<DetectionBox> detections = await detectionService.detectObjects(originalImagePath);
      
      // Save to database with visualized image path
      final DetectionResult result = DetectionResult(
        eggCount: detections.length,
        imagePath: savedImageWithVisualization,
        timestamp: DateTime.now(),
        sessionId: _currentSessionId,
      );
      
      await DatabaseService.instance.createDetectionResult(result);
      
      // Update session total
      final sessionTotal = await DatabaseService.instance.getTotalEggsBySession(_currentSessionId);
      
      // Delete original image (optional)
      if (await File(originalImagePath).exists()) {
        await File(originalImagePath).delete();
      }
      
      setState(() {
        _currentDetections = detections;
        _sessionTotalEggs = sessionTotal;
        _isDetecting = false;
        _isCapturing = false;
        _lastDetectionResult = '${detections.length} telur terdeteksi';
      });
      
      // Show success animation and feedback
      _showSuccessAnimation();
      
      // Auto-hide success overlay after 3 seconds
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          setState(() {
            _showSuccessOverlay = false;
          });
        }
      });
      
      // Show detailed result dialog after a short delay
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          _showDetectionResult(detections.length, savedImageWithVisualization);
        }
      });
      
    } catch (e) {
      print('Capture and detection error: $e');
      setState(() {
        _isDetecting = false;
        _isCapturing = false;
      });
      
      _showErrorSnackbar('Error saat deteksi: $e');
    }
  }

  void _showSuccessAnimation() {
    setState(() {
      _showSuccessOverlay = true;
    });
    
    _successAnimationController.forward().then((_) {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          _successAnimationController.reverse();
        }
      });
    });
    
    // Success haptic feedback
    HapticFeedback.selectionClick();
    Future.delayed(const Duration(milliseconds: 100), () {
      HapticFeedback.selectionClick();
    });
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

  void _showDetectionResult(int eggCount, String imagePath) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Success icon with animation
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.green.withOpacity(0.1),
                  ),
                  child: const Icon(
                    Icons.check_circle,
                    size: 50,
                    color: Colors.green,
                  ),
                ),
                
                const SizedBox(height: 16),
                
                const Text(
                  'Deteksi Berhasil!',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Image with rounded corners and shadow
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(
                      File(imagePath),
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                
                const SizedBox(height: 20),
                
                // Results info in cards
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.teal.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '$eggCount',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.teal,
                              ),
                            ),
                            const Text(
                              'Telur Terdeteksi',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                    
                    const SizedBox(width: 12),
                    
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '$_sessionTotalEggs',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.orange,
                              ),
                            ),
                            const Text(
                              'Total Sesi',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 20),
                
                // Action buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop(); // Tutup dialog
                          // Reset deteksi sebelumnya agar overlay hilang
                          if (mounted) {
                            setState(() {
                              _currentDetections = [];
                            });
                          }
                        },
                        icon: const Icon(Icons.camera_alt, size: 18),
                        label: const Text('Lanjut Deteksi'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: Colors.teal),
                          foregroundColor: Colors.teal,
                        ),
                      ),
                    ),
                    
                    const SizedBox(width: 12),
                    
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          Navigator.of(context).pop(); // Back to home
                        },
                        icon: const Icon(Icons.home, size: 18),
                        label: const Text('Selesai'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Deteksi Real-time'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.teal,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.teal.withOpacity(0.3),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.egg, size: 16, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  '$_sessionTotalEggs',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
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
        // Camera preview with rounded corners
        Positioned.fill(
          child: Container(
            margin: const EdgeInsets.all(8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CameraPreview(_cameraController!),
            ),
          ),
        ),
        
        // Detection overlay - HANYA muncul jika ada deteksi aktif
        if (_currentDetections.isNotEmpty)
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(8),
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
        
        // Success overlay with animation
        if (_showSuccessOverlay)
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.3),
              child: Center(
                child: ScaleTransition(
                  scale: _successScaleAnimation,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle,
                          size: 60,
                          color: Colors.green,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _lastDetectionResult,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Total sesi: $_sessionTotalEggs',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        
        // Detection counter overlay (top left)
        if (_currentDetections.isNotEmpty && !_showSuccessOverlay)
          Positioned(
            top: 24,
            left: 24,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.9),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 4,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.visibility, color: Colors.white, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    '${_currentDetections.length} telur',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        
        // Loading overlay
        if (_isDetecting)
          Positioned.fill(
            child: Container(
              color: Colors.black.withOpacity(0.7),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        color: Colors.teal,
                        strokeWidth: 3,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Mendeteksi telur...',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Mohon tunggu sebentar',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        
        // Bottom controls with better design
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
                  Colors.black.withOpacity(0.8),
                  Colors.transparent,
                ],
              ),
            ),
            child: SafeArea(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Flash toggle
                  _buildControlButton(
                    onTap: _toggleFlash,
                    icon: _cameraController?.value.flashMode == FlashMode.torch
                        ? Icons.flash_on
                        : Icons.flash_off,
                    isEnabled: !_isCapturing,
                  ),
                  
                  // Capture button with animation
                  ScaleTransition(
                    scale: _captureScaleAnimation,
                    child: GestureDetector(
                      onTap: _isCapturing ? null : _captureAndDetect,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                          color: _isCapturing ? Colors.grey : Colors.teal,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.teal.withOpacity(0.3),
                              blurRadius: 8,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: Icon(
                          _isCapturing ? Icons.hourglass_empty : Icons.camera_alt,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                  
                  // Switch camera
                  _buildControlButton(
                    onTap: _switchCamera,
                    icon: Icons.switch_camera,
                    isEnabled: !_isCapturing && (_cameras?.length ?? 0) > 1,
                  ),
                ],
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
        color: Colors.black.withOpacity(0.5),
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
          size: 28,
        ),
      ),
    );
  }

  Future<void> _toggleFlash() async {
    if (!_isCameraInitialized) return;
    
    try {
      final currentFlashMode = _cameraController!.value.flashMode;
      final newFlashMode = currentFlashMode == FlashMode.torch
          ? FlashMode.off
          : FlashMode.torch;
      
      await _cameraController!.setFlashMode(newFlashMode);
      setState(() {});
      
      HapticFeedback.selectionClick();
    } catch (e) {
      print('Flash toggle error: $e');
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras == null || _cameras!.length <= 1) return;
    
    try {
      final currentCameraIndex = _cameras!.indexOf(_cameraController!.description);
      final nextCameraIndex = (currentCameraIndex + 1) % _cameras!.length;
      
      await _cameraController!.dispose();
      
      _cameraController = CameraController(
        _cameras![nextCameraIndex],
        ResolutionPreset.high,
        enableAudio: false,
      );
      
      await _cameraController!.initialize();
      setState(() {});
      
      HapticFeedback.selectionClick();
    } catch (e) {
      print('Camera switch error: $e');
      _showErrorSnackbar('Gagal mengganti kamera');
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _successAnimationController.dispose();
    _captureAnimationController.dispose();
    super.dispose();
  }
}