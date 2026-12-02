import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

class YoloService {
  late Interpreter interpreter;
  bool _isLoaded = false;

  static const String modelPath = 'assets/models/yolov8n.tflite';
  static const int inputSize = 640;
  static const double confidenceThreshold = 0.25;
  static const double iouThreshold = 0.45;
  static const int maxDetections = 5;

  bool get isReady => _isLoaded;

  Future<void> loadModel() async {
    try {
      interpreter = await Interpreter.fromAsset(modelPath);
      _isLoaded = true;
      print('YOLO model loaded successfully');
      print('Input shape: ${interpreter.getInputTensor(0).shape}');
      print('Output shape: ${interpreter.getOutputTensor(0).shape}');
    } catch (e) {
      print('Error loading YOLO model: $e');
    }
  }

  Future<List<Detection>> detectObjects(img.Image image) async {
    if (!_isLoaded) {
      return [];
    }

    try {
      final resized =
          img.copyResize(image, width: inputSize, height: inputSize);
      final input = imageToInputTensor(resized);

      final outputShape = interpreter.getOutputTensor(0).shape;
      final output = List.generate(
        outputShape[0],
        (_) => List.generate(
          outputShape[1],
          (_) => List.filled(outputShape[2], 0.0),
        ),
      );

      interpreter.run(input, output);
      return parseDetections(output, image.width, image.height);
    } catch (e) {
      print('Error in detectObjects: $e');
      return [];
    }
  }

  List<List<List<List<double>>>> imageToInputTensor(img.Image image) {
    final imageData = List.generate(
      inputSize,
      (y) => List.generate(
        inputSize,
        (x) {
          final pixel = image.getPixelSafe(x, y);
          return [
            pixel.r.toInt() / 255.0,
            pixel.g.toInt() / 255.0,
            pixel.b.toInt() / 255.0,
          ];
        },
      ),
    );

    return [imageData];
  }

  List<Detection> parseDetections(
    List<List<List<double>>> output,
    int imgWidth,
    int imgHeight,
  ) {
    final detections = <Detection>[];
    if (output.isEmpty || output[0].isEmpty) return detections;

    final predictions = output[0];
    final candidateCount = predictions[0].length;
    final classCount = predictions.length - 4;

    print('Parsing detections from $candidateCount predictions');

    for (int i = 0; i < candidateCount; i++) {
      double maxConfidence = 0;
      int classId = 0;

      for (int c = 0; c < classCount; c++) {
        final conf = predictions[c + 4][i];
        if (conf > maxConfidence) {
          maxConfidence = conf;
          classId = c;
        }
      }

      if (maxConfidence < confidenceThreshold) continue;

      final x = predictions[0][i];
      final y = predictions[1][i];
      final w = predictions[2][i];
      final h = predictions[3][i];

      final left =
          (((x - w / 2) * imgWidth / inputSize).clamp(0.0, imgWidth.toDouble()))
              .toDouble();
      final top = (((y - h / 2) * imgHeight / inputSize)
              .clamp(0.0, imgHeight.toDouble()))
          .toDouble();
      final right = (((x + w / 2) * imgWidth / inputSize)
              .clamp(0.0, imgWidth.toDouble()))
          .toDouble();
      final bottom = (((y + h / 2) * imgHeight / inputSize)
              .clamp(0.0, imgHeight.toDouble()))
          .toDouble();

      if (right <= left || bottom <= top) continue;

      detections.add(
        Detection(
          classId: classId,
          confidence: maxConfidence,
          left: left,
          top: top,
          right: right,
          bottom: bottom,
        ),
      );
    }

    detections.sort((a, b) => b.confidence.compareTo(a.confidence));
    return applyNonMaxSuppression(detections);
  }

  List<Detection> applyNonMaxSuppression(List<Detection> detections) {
    final selected = <Detection>[];
    final remaining = List<Detection>.from(detections);

    while (remaining.isNotEmpty) {
      final current = remaining.removeAt(0);
      selected.add(current);
      if (selected.length >= maxDetections) {
        break;
      }
      remaining.removeWhere(
        (candidate) =>
            candidate.classId == current.classId &&
            intersectionOverUnion(current, candidate) > iouThreshold,
      );
    }

    return selected;
  }

  double intersectionOverUnion(Detection a, Detection b) {
    final intersectionLeft = a.left > b.left ? a.left : b.left;
    final intersectionTop = a.top > b.top ? a.top : b.top;
    final intersectionRight = a.right < b.right ? a.right : b.right;
    final intersectionBottom = a.bottom < b.bottom ? a.bottom : b.bottom;

    final intersectionWidth = intersectionRight - intersectionLeft;
    final intersectionHeight = intersectionBottom - intersectionTop;

    if (intersectionWidth <= 0 || intersectionHeight <= 0) {
      return 0.0;
    }

    final intersectionArea = intersectionWidth * intersectionHeight;
    final areaA = (a.right - a.left) * (a.bottom - a.top);
    final areaB = (b.right - b.left) * (b.bottom - b.top);
    final unionArea = areaA + areaB - intersectionArea;

    if (unionArea <= 0) {
      return 0.0;
    }

    return intersectionArea / unionArea;
  }

  void dispose() {
    if (_isLoaded) {
      interpreter.close();
    }
  }
}

class Detection {
  int classId;
  double confidence;
  double left;
  double top;
  double right;
  double bottom;

  Detection({
    required this.classId,
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  static const List<String> classes = [
    'person',
    'bicycle',
    'car',
    'motorcycle',
    'airplane',
    'bus',
    'train',
    'truck',
    'boat',
    'traffic light',
    'fire hydrant',
    'stop sign',
    'parking meter',
    'bench',
    'cat',
    'dog',
    'horse',
    'sheep',
    'cow',
    'elephant',
    'bear',
    'zebra',
    'giraffe',
    'backpack',
    'umbrella',
    'handbag',
    'tie',
    'suitcase',
    'frisbee',
    'skis',
    'snowboard',
    'sports ball',
    'kite',
    'baseball bat',
    'baseball glove',
    'skateboard',
    'surfboard',
    'tennis racket',
    'bottle',
    'wine glass',
    'cup',
    'fork',
    'knife',
    'spoon',
    'bowl',
    'banana',
    'apple',
    'sandwich',
    'orange',
    'broccoli',
    'carrot',
    'hot dog',
    'pizza',
    'donut',
    'cake',
    'chair',
    'couch',
    'potted plant',
    'bed',
    'dining table',
    'toilet',
    'tv',
    'laptop',
    'mouse',
    'remote',
    'keyboard',
    'microwave',
    'oven',
    'toaster',
    'sink',
    'refrigerator',
    'book',
    'clock',
    'vase',
    'scissors',
    'teddy bear',
    'hair drier',
    'toothbrush'
  ];

  String getClassName() {
    return classId >= 0 && classId < classes.length
        ? classes[classId]
        : 'unknown';
  }
}
