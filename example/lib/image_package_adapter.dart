import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'operation.dart';
import 'plugin_adapter.dart';

class ImagePackageAdapter implements PluginAdapter {
  img.Image? _originalImage;
  img.Image? _currentImage;

  @override
  String get name => 'image (Dart)';

  @override
  Future<void> initialize() async {
    // Nothing to initialize
  }

  @override
  Future<void> loadImage(Uint8List bytes) async {
    _originalImage = img.decodeImage(bytes);
    _currentImage = _originalImage!.clone();
  }

  @override
  Future<void> applyOperation(Operation op) async {
    if (_currentImage == null) return;
    switch (op) {
      case Operation.resize:
        _currentImage = img.copyResize(
          _currentImage!,
          width: op.params['width'],
          height: op.params['height'],
        );
        break;
      case Operation.resizeToFit:
      // image package doesn't have direct "fit", we simulate
        _currentImage = img.copyResize(
          _currentImage!,
          width: op.params['maxWidth'],
          height: op.params['maxHeight'],
        );
        break;
      case Operation.crop:
        final w = _currentImage!.width;
        final h = _currentImage!.height;
        final cropSize = (w * 0.5).toInt();
        _currentImage = img.copyCrop(
          _currentImage!,
          x: (w - cropSize) ~/ 2,
          y: (h - cropSize) ~/ 2,
          width: cropSize,
          height: cropSize,
        );
        break;
      case Operation.rotate90:
        _currentImage = img.copyRotate(_currentImage!, angle: 90);
        break;
      case Operation.flipHorizontal:
        _currentImage = img.flipHorizontal(_currentImage!);
        break;
      case Operation.grayscale:
        _currentImage = img.grayscale(_currentImage!);
        break;
      case Operation.invert:
        _currentImage = img.invert(_currentImage!);
        break;
      case Operation.blur:
      // image package blur is quite slow; use kernel size approx
        _currentImage = img.gaussianBlur(_currentImage!, radius: 3);
        break;
      case Operation.brightness:
        _currentImage = img.contrast(_currentImage!, contrast: op.params['value']);
        break;
      case Operation.contrast:
        _currentImage = img.contrast(_currentImage!, contrast: op.params['value'] / 100);
        break;
      case Operation.saturation:
      // Not directly supported; skip
        break;
      case Operation.hue:
      // Not directly supported; skip
        break;
      case Operation.resizeAndGrayscale:
        _currentImage = img.copyResize(_currentImage!, width: 600, height: 600);
        _currentImage = img.grayscale(_currentImage!);
        break;
    }
    // Force image processing by encoding to PNG
    img.encodePng(_currentImage!);
  }

  @override
  Future<Uint8List?> getRenderedImage() async {
    if (_currentImage == null) return null;
    return img.encodePng(_currentImage!);
  }

  @override
  Future<void> dispose() async {}

  @override
  bool supports(Operation op) {
    // saturation and hue not supported
    return op != Operation.saturation && op != Operation.hue;
  }
}