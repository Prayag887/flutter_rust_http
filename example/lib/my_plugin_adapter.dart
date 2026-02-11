import 'dart:typed_data';
import 'package:flutter_rust_http/flutter_rust_http.dart';
import 'package:image_picker/image_picker.dart'; // for ImageFormat
import 'operation.dart';
import 'plugin_adapter.dart';

class MyPluginAdapter implements PluginAdapter {
  late ImageClient _client;
  Uint8List? _originalBytes;

  @override
  String get name => 'Your Plugin (Rust)';

  @override
  Future<void> initialize() async {
    // await ImageClient.initialize();
    _client = ImageClient();
  }

  @override
  Future<void> loadImage(Uint8List bytes) async {
    _originalBytes = bytes;
    await _client.loadFromBytes(bytes);
  }

  @override
  Future<void> applyOperation(Operation op) async {
    switch (op) {
      case Operation.resize:
        await _client.resize(
          width: op.params['width'],
          height: op.params['height'],
        );
        break;
      case Operation.resizeToFit:
        await _client.resizeToFit(
          maxWidth: op.params['maxWidth'],
          maxHeight: op.params['maxHeight'],
        );
        break;
      case Operation.crop:
        final (w, h) = await _client.getDimensions();
        final cropSize = (w * 0.5).toInt();
        await _client.crop(
          x: (w - cropSize) ~/ 2,
          y: (h - cropSize) ~/ 2,
          width: cropSize,
          height: cropSize,
        );
        break;
      case Operation.rotate90:
        await _client.rotate(op.params['degrees']);
        break;
      case Operation.flipHorizontal:
        await _client.flipHorizontal();
        break;
      case Operation.grayscale:
        await _client.grayscale();
        break;
      case Operation.invert:
        await _client.invert();
        break;
      case Operation.blur:
        await _client.blur(op.params['sigma']);
        break;
      case Operation.brightness:
        await _client.adjustBrightness(op.params['value']);
        break;
      case Operation.contrast:
        await _client.adjustContrast(op.params['value']);
        break;
      case Operation.saturation:
        await _client.adjustSaturation(op.params['value']);
        break;
      case Operation.hue:
        await _client.adjustHue(op.params['value']);
        break;
      case Operation.resizeAndGrayscale:
        await _client.resizeAndFilter(
          width: op.params['width'],
          height: op.params['height'],
          filter: FilterType.grayscale,
        );
        break;
    }
  }

  @override
  Future<Uint8List?> getRenderedImage() async {
    return await _client.getBytes(ImageFormat.png);
  }

  @override
  Future<void> dispose() async {
    _client.dispose();
  }

  @override
  bool supports(Operation op) {
    // Your plugin supports all operations we test
    return true;
  }
}