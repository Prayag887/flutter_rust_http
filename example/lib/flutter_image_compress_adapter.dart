import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'operation.dart';
import 'plugin_adapter.dart';

class FlutterImageCompressAdapter implements PluginAdapter {
  Uint8List? _originalBytes;
  Uint8List? _currentBytes;

  @override
  String get name => 'flutter_image_compress';

  @override
  Future<void> initialize() async {}

  @override
  Future<void> loadImage(Uint8List bytes) async {
    _originalBytes = bytes;
    _currentBytes = bytes;
  }

  @override
  Future<void> applyOperation(Operation op) async {
    if (_currentBytes == null) return;
    switch (op) {
      case Operation.resize:
        _currentBytes = await FlutterImageCompress.compressWithList(
          _currentBytes!,
          minWidth: op.params['width'],
          minHeight: op.params['height'],
          format: CompressFormat.png,
        );
        break;
      case Operation.resizeToFit:
        _currentBytes = await FlutterImageCompress.compressWithList(
          _currentBytes!,
          minWidth: op.params['maxWidth'],
          minHeight: op.params['maxHeight'],
          format: CompressFormat.png,
        );
        break;
      case Operation.rotate90:
      // rotate not directly supported, skip
        break;
      case Operation.grayscale:
      // Not directly supported; skip
        break;
    // ... other ops are mostly unsupported; we skip
      default:
        break;
    }
  }

  @override
  Future<Uint8List?> getRenderedImage() async => _currentBytes;

  @override
  Future<void> dispose() async {}

  @override
  bool supports(Operation op) {
    // Only resize operations are reliably supported
    return op == Operation.resize || op == Operation.resizeToFit;
  }
}