# Visual Assist (`visual_assist_project`)

A Flutter assistive-vision mobile application designed to help visually impaired users navigate their surroundings using real-time on-device **YOLOv8n object detection**, **hazard-level classification**, **optical character recognition (OCR)**, and **Text-to-Speech (TTS)** audio guidance.

---

## Key Features

- **Real-Time Object Detection (YOLOv8n + TFLite):**
  - Processes live frames from the back camera (`ResolutionPreset.medium`) every `800 ms`.
  - Runs inference on-device using `assets/models/yolov8n.tflite` (`640×640` RGB input, 80 COCO classes) via `tflite_flutter`.
  - Filters predictions with a `0.25` confidence threshold and Non-Maximum Suppression (`IoU` threshold `0.45`, up to `5` detections).
  - Highlights the highest-scoring object (`confidence × bounding box area`) with a live bounding box and confidence overlay (`DetectionPainter`).

- **Rule-Based Hazard Classification (`DecisionLogic`):**
  - **`HIGH`:** `bicycle`, `car`, `motorcycle`, `bus`, `truck`, `traffic light`, `stop sign` (and `stairs` when supported by a custom model)
  - **`MEDIUM`:** `person`, `bench`, `chair`, `table`, `potted plant`
  - **`LOW`:** Other large (`width > 200`) objects positioned in the center/upper path (`top < 300`)
  - **`IGNORE`:** All other detections or clear scenes

- **Spoken Audio Guidance (`TtsService`):**
  - Announces the primary hazard and estimated proximity (`"near"` when bounding box width `> 180`, otherwise `"ahead"`), e.g., `"Warning. car detected near."`
  - Uses `flutter_tts` (`en-US`, speech rate `0.45`) with speech throttling (`2s` interval, up to `2` repeats for the same message) to avoid repetitive audio clutter.

- **On-Device Text Recognition / OCR (`OcrService`):**
  - Uses `google_mlkit_text_recognition` on camera frames (`NV21`, throttled to `1s` intervals) when no objects are detected (`useOcrOnlyWhenNoObjects = true`), displaying extracted text in the bottom info panel.

---

## Project Structure

```text
visual_assist_project/
├── assets/
│   └── models/
│       └── yolov8n.tflite          # Pre-trained YOLOv8n TFLite model (COCO 80 classes)
├── lib/
│   ├── main.dart                   # App entry point (VisualAssistApp)
│   ├── camera_view.dart            # Camera stream, YUV->RGB conversion, UI overlay & pipeline orchestration
│   ├── yolo_service.dart           # TFLite interpreter, tensor preprocessing, output parsing & NMS
│   ├── decision_logic.dart         # Hazard-level classification rules
│   ├── ocr_service.dart            # Google ML Kit text recognition wrapper
│   └── ttf_service.dart            # Flutter TTS wrapper (TtsService)
├── test/
│   └── decision_logic_test.dart    # Unit tests for DecisionLogic
└── pubspec.yaml                    # Dependencies and asset declarations
```

---

## Tech Stack & Dependencies

| Package | Version | Purpose |
| --- | --- | --- |
| Flutter / Dart SDK | `>=3.0.0 <4.0.0` | Cross-platform mobile framework |
| `camera` | `^0.10.5+9` | Live camera preview and image stream |
| `tflite_flutter` | `^0.11.0` | On-device YOLOv8n TensorFlow Lite inference |
| `google_mlkit_text_recognition` | `^0.11.0` | On-device OCR text recognition |
| `flutter_tts` | `^3.8.5` | Spoken hazard and navigation alerts |
| `image` | `^4.0.0` | YUV-to-RGB conversion, rotation, and resizing |

---

## Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (with Dart `>=3.0.0 <4.0.0`)
- Android Studio / Xcode and a **physical mobile device** (recommended for live camera, TFLite inference, and ML Kit OCR)

### Installation & Running

1. **Clone the repository:**
   ```bash
   git clone https://github.com/asjaggan1-cmd/visual_assist_project.git
   cd visual_assist_project
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Run the app on a connected device:**
   ```bash
   flutter run
   ```

4. **Run unit tests:**
   ```bash
   flutter test
   ```

---

## Known Limitations

- **Staircase detection:** `DecisionLogic` includes a `'stairs'` rule, but the bundled standard COCO `yolov8n.tflite` model does not include a staircase class. Supporting stairs requires fine-tuning/exporting a custom YOLOv8 TFLite model and updating the class labels in `lib/yolo_service.dart`.
- **OCR trigger mode:** By default, OCR only runs when no objects are detected in the current frame (`useOcrOnlyWhenNoObjects = true` in `lib/camera_view.dart`).
