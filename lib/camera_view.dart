import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'yolo_service.dart';
import 'ocr_service.dart';
import 'decision_logic.dart';
import 'ttf_service.dart';

class CameraView extends StatefulWidget {
  const CameraView({super.key});

  @override
  State<CameraView> createState() => _CameraViewState();
}

class _CameraViewState extends State<CameraView> {
  static const bool useOcrOnlyWhenNoObjects = true;
  static const bool enableOcr = true;
  static const Duration frameProcessingInterval = Duration(milliseconds: 800);
  static const Duration ocrInterval = Duration(seconds: 1);
  static const Duration speechInterval = Duration(seconds: 2);

  CameraController? controller;
  final YoloService yoloService = YoloService();
  final OcrService ocrService = OcrService();
  final TtsService ttsService = TtsService();

  String cameraError = '';

  List<Detection> detections = [];
  String recognizedText = '';
  bool isProcessing = false;
  String hazardLevel = 'IGNORE';
  String guidanceMessage = 'Scanning for obstacles';
  DateTime _lastProcessedAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastOcrAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSpokenAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _lastSpokenMessage = '';
  int _lastSpokenCount = 0;
  Detection? primaryDetection;
  double _lastFrameWidth = 640;

  @override
  void initState() {
    super.initState();
    // prepare model even if camera initialization later fails
    yoloService.loadModel();
    initCamera();
  }

  Future<void> initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          cameraError = 'No cameras found';
        });
        return;
      }
      final preferredCamera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      controller = CameraController(
        preferredCamera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller!.initialize();
      await yoloService.loadModel();

      // Start image stream processing
      startImageStream();
      setState(() {});
    } catch (e) {
      print('Camera initialization error: $e');
      setState(() {
        cameraError = e.toString();
      });
    }
  }

  void startImageStream() {
    controller!.startImageStream((CameraImage image) async {
      if (isProcessing) return;
      final now = DateTime.now();
      if (now.difference(_lastProcessedAt) < frameProcessingInterval) {
        return;
      }

      isProcessing = true;
      _lastProcessedAt = now;

      try {
        final convertedImage = convertCameraImage(image);
        _lastFrameWidth = convertedImage.width.toDouble();
        final results = await yoloService.detectObjects(convertedImage);

        // Determine hazard level based on detections
        String newHazardLevel = 'IGNORE';
        String newGuidanceMessage =
            'No important object detected. Current view may contain unsupported classes.';
        Detection? bestDetection;
        double bestScore = 0;

        for (var detection in results) {
          String className = detection.getClassName();
          bool isLarge = (detection.right - detection.left) > 200;
          bool isInPath = detection.top < 300; // Center area

          String level = DecisionLogic.decide(
            object: className,
            isLarge: isLarge,
            isInPath: isInPath,
          );

          if (level == 'HIGH') {
            newHazardLevel = 'HIGH';
          } else if (level == 'MEDIUM' && newHazardLevel != 'HIGH') {
            newHazardLevel = 'MEDIUM';
          }

          final area =
              (detection.right - detection.left) * (detection.bottom - detection.top);
          final score = detection.confidence * area;
          if (score > bestScore) {
            bestScore = score;
            bestDetection = detection;
          }
        }

        if (bestDetection != null) {
          newGuidanceMessage = buildGuidanceMessage(
            bestDetection,
            newHazardLevel,
          );
        }

        String ocrText = '';
        final shouldRunOcr = enableOcr &&
            (!useOcrOnlyWhenNoObjects || results.isEmpty) &&
            now.difference(_lastOcrAt) >= ocrInterval;

        if (shouldRunOcr) {
          try {
            // Concatenate plane bytes for NV21 format
            int totalBytes = 0;
            for (final plane in image.planes) {
              totalBytes += plane.bytes.length;
            }
            final allBytes = Uint8List(totalBytes);
            int offset = 0;
            for (final plane in image.planes) {
              allBytes.setRange(offset, offset + plane.bytes.length, plane.bytes);
              offset += plane.bytes.length;
            }

            ocrText = await ocrService.readText(
              InputImage.fromBytes(
                bytes: allBytes,
                metadata: InputImageMetadata(
                  size: Size(image.width.toDouble(), image.height.toDouble()),
                  rotation: InputImageRotation.rotation270deg,
                  format: InputImageFormat.nv21,
                  bytesPerRow: image.planes[0].bytesPerRow,
                ),
              ),
            );
            _lastOcrAt = now;
          } catch (e) {
            print('OCR error: $e');
          }
        }

        if (results.isEmpty && ocrText.isNotEmpty) {
          newGuidanceMessage = 'No object detected. Text available.';
        }

        setState(() {
          detections = bestDetection == null ? [] : [bestDetection];
          primaryDetection = bestDetection;
          recognizedText = ocrText;
          hazardLevel = newHazardLevel;
          guidanceMessage = newGuidanceMessage;
        });

        unawaited(speakGuidanceIfNeeded(newGuidanceMessage, now));
      } catch (e) {
        print('Error processing frame: $e');
      } finally {
        isProcessing = false;
      }
    });
  }

  img.Image convertCameraImage(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final rgbImage = img.Image(width: width, height: height);

    final yRowStride = image.planes[0].bytesPerRow;
    final uvRowStride = image.planes[1].bytesPerRow;
    final uvPixelStride = image.planes[1].bytesPerPixel ?? 1;

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final yIndex = y * yRowStride + x;
        final uvIndex = (y ~/ 2) * uvRowStride + (x ~/ 2) * uvPixelStride;

        final yValue = image.planes[0].bytes[yIndex];
        final uValue = image.planes[1].bytes[uvIndex];
        final vValue = image.planes[2].bytes[uvIndex];

        int r = (yValue + (1.370705 * (vValue - 128))).round();
        int g =
            (yValue - (0.337633 * (uValue - 128)) - (0.698001 * (vValue - 128)))
                .round();
        int b = (yValue + (1.732446 * (uValue - 128))).round();

        r = r.clamp(0, 255);
        g = g.clamp(0, 255);
        b = b.clamp(0, 255);

        rgbImage.setPixelRgba(x, y, r, g, b, 255);
      }
    }

    return img.copyRotate(rgbImage, angle: 90);
  }

  String buildGuidanceMessage(
    Detection detection,
    String hazardLevel,
  ) {
    final object = detection.getClassName();
    final width = detection.right - detection.left;
    final near = width > 180 ? 'near' : 'ahead';

    if (hazardLevel == 'HIGH') {
      return 'Warning. $object detected $near.';
    }

    if (hazardLevel == 'MEDIUM') {
      return '$object detected $near.';
    }

    return '$object detected.';
  }

  Future<void> speakGuidanceIfNeeded(String message, DateTime now) async {
    if (message.isEmpty) return;

    if (message != _lastSpokenMessage) {
      _lastSpokenMessage = message;
      _lastSpokenCount = 0;
    }

    if (_lastSpokenCount >= 2) {
      return;
    }

    final enoughTimePassed = now.difference(_lastSpokenAt) >= speechInterval;
    if (!enoughTimePassed) {
      return;
    }

    await ttsService.speak(message);
    _lastSpokenAt = now;
    _lastSpokenCount += 1;
  }

  @override
  Widget build(BuildContext context) {
    if (cameraError.isNotEmpty) {
      return Scaffold(
        body: Center(child: Text('Camera error: $cameraError')),
      );
    }

    if (controller == null || !(controller!.value.isInitialized)) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          // Camera preview
          CameraPreview(controller!),

          // Detection boxes overlay
          CustomPaint(
            painter: DetectionPainter(
              detections: detections,
              screenSize: Size(
                controller!.value.previewSize?.height ?? 0,
                controller!.value.previewSize?.width ?? 0,
              ),
            ),
            size: Size.infinite,
          ),

          // Info panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Colors.black.withOpacity(0.7),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Hazard level
                  Row(
                    children: [
                      const Text(
                        'Hazard: ',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: hazardLevel == 'HIGH'
                              ? Colors.red
                              : hazardLevel == 'MEDIUM'
                                  ? Colors.orange
                                  : Colors.green,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          hazardLevel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Detections
                  if (detections.isNotEmpty)
                    Text(
                      detections
                          .map((d) =>
                              '${d.getClassName()} (${(d.confidence * 100).toStringAsFixed(1)}%)')
                          .join(', '),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),

                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      guidanceMessage,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),

                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Note: staircase detection is not supported by the current YOLO COCO model.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                      ),
                    ),
                  ),

                  // Recognized text
                  if (recognizedText.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Text:\n$recognizedText',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                        maxLines: 8,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    controller?.dispose();
    yoloService.dispose();
    ocrService.dispose();
    ttsService.dispose();
    super.dispose();
  }
}

class DetectionPainter extends CustomPainter {
  final List<Detection> detections;
  final Size screenSize;

  DetectionPainter({
    required this.detections,
    required this.screenSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.green
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final textPaint = TextPainter(
      textDirection: TextDirection.ltr,
    );

    for (var detection in detections) {
      // Draw bounding box
      Rect rect = Rect.fromLTRB(
        detection.left * size.width / screenSize.width,
        detection.top * size.height / screenSize.height,
        detection.right * size.width / screenSize.width,
        detection.bottom * size.height / screenSize.height,
      );

      canvas.drawRect(rect, paint);

      // Draw label
      final span = TextSpan(
        text:
            '${detection.getClassName()} ${(detection.confidence * 100).toStringAsFixed(0)}%',
        style: const TextStyle(
          color: Colors.green,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      );
      textPaint.text = span;
      textPaint.layout();
      textPaint.paint(
        canvas,
        Offset(detection.left * size.width / screenSize.width,
            detection.top * size.height / screenSize.height - 20),
      );
    }
  }

  @override
  bool shouldRepaint(DetectionPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.screenSize != screenSize;
  }
}
