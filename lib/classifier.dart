import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class TeaLeafClassifier {
  Interpreter? _interpreter;
  List<String> _labels = [];
  bool _isModelLoaded = false;

  bool get isModelLoaded => _isModelLoaded;

  Future<void> loadModel() async {
    try {
      print('Loading TFLite model...');
      
      // Load labels
      final labelsData = await rootBundle.loadString('assets/models/labels.json');
      final labelsJson = jsonDecode(labelsData);
      _labels = List<String>.from(labelsJson['class_names']);
      
      print('Labels loaded: $_labels');
      
      // Try to load TFLite model (will fail if model doesn't exist yet)
      try {
        _interpreter = await Interpreter.fromAsset('assets/models/model.tflite');
        _isModelLoaded = true;
        print('✅ Model loaded successfully');
      } catch (e) {
        print('⚠️ Model file not found. Please train and export the model first.');
        print('   For now, the app will run in demo mode.');
        _isModelLoaded = false;
      }
      
    } catch (e) {
      print('❌ Error loading model: $e');
      _isModelLoaded = false;
    }
  }

  Future<Map<String, dynamic>> classifyImage(File imageFile) async {
    if (!_isModelLoaded) {
      // Demo mode - return mock predictions
      return {
        'prediction': _labels[0],
        'confidence': 85.5,
        'all_probabilities': {
          _labels[0]: 0.855,
          _labels[1]: 0.100,
          _labels[2]: 0.045,
        },
        'demo_mode': true,
      };
    }

    try {
      // Load and preprocess image
      final imageBytes = await imageFile.readAsBytes();
      img.Image? image = img.decodeImage(imageBytes);
      
      if (image == null) {
        throw Exception('Failed to decode image');
      }

      // Resize to 224x224
      img.Image resized = img.copyResize(image, width: 224, height: 224);

      // Convert to input tensor [1, 224, 224, 3] with normalization
      var input = _imageToByteListFloat32(resized);

      // Prepare output tensor
      var output = List.filled(_labels.length, 0.0).reshape([1, _labels.length]);

      // Run inference
      _interpreter?.run(input, output);

      // Get probabilities
      Map<String, double> probabilities = {};
      for (int i = 0; i < _labels.length; i++) {
        probabilities[_labels[i]] = output[0][i];
      }

      // Find top prediction
      var sorted = probabilities.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      return {
        'prediction': sorted.first.key,
        'confidence': sorted.first.value * 100,
        'all_probabilities': probabilities,
        'demo_mode': false,
      };
      
    } catch (e) {
      print('Error during classification: $e');
      rethrow;
    }
  }

  List<List<List<List<double>>>> _imageToByteListFloat32(img.Image image) {
    // Create tensor with shape [1, 224, 224, 3]
    var convertedBytes = List.generate(
      1,
      (index) => List.generate(
        224,
        (y) => List.generate(
          224,
          (x) => List.generate(3, (c) {
            var pixel = image.getPixel(x, y);
            double value;
            
            // Extract RGB values
            if (c == 0) {
              value = pixel.r.toDouble();
            } else if (c == 1) {
              value = pixel.g.toDouble();
            } else {
              value = pixel.b.toDouble();
            }

            // Normalize using ImageNet mean and std
            value = value / 255.0;
            
            // ImageNet normalization
            const mean = [0.485, 0.456, 0.406];
            const std = [0.229, 0.224, 0.225];
            value = (value - mean[c]) / std[c];

            return value;
          }),
        ),
      ),
    );

    return convertedBytes;
  }

  void dispose() {
    _interpreter?.close();
  }
}
