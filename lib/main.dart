import 'package:flutter/material.dart';
import 'camera_view.dart';

void main() {
  runApp(const VisualAssistApp());
}

class VisualAssistApp extends StatelessWidget {
  const VisualAssistApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: CameraView(),
    );
  }
}
