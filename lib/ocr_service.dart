import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class OcrService {
  final textRecognizer = TextRecognizer();

  Future<String> readText(InputImage image) async {
    try {
      final result = await textRecognizer.processImage(image);
      final lines = <String>[];

      for (final block in result.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.isNotEmpty) {
            lines.add(text);
          }
        }
      }

      if (lines.isEmpty) {
        return result.text;
      }

      return lines.join('\n');
    } catch (e) {
      print('OCR processing error: $e');
      return '';
    }
  }

  void dispose() {
    textRecognizer.close();
  }
}
