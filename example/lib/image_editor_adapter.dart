// import 'dart:typed_data';
// import 'package:image_editor/image_editor.dart';
// import 'operation.dart';
// import 'plugin_adapter.dart';
//
// class ImageEditorAdapter implements PluginAdapter {
//   Uint8List? _originalBytes;
//   Uint8List? _currentBytes;
//
//   @override
//   String get name => 'image_editor';
//
//   @override
//   Future<void> initialize() async {}
//
//   @override
//   Future<void> loadImage(Uint8List bytes) async {
//     _originalBytes = bytes;
//     _currentBytes = bytes;
//   }
//
//   @override
//   Future<void> applyOperation(Operation op) async {
//     if (_currentBytes == null) return;
//     final editor = ImageEditor.editImage(
//       image: _currentBytes!, imageEditorOption: ImageEditorOption(),
//     );
//
//     switch (op) {
//       case Operation.resize:
//         editor.resize(width: op.params['width'], height: op.params['height']);
//         break;
//       case Operation.resizeToFit:
//       // Not directly supported; use resize
//         editor.resize(width: op.params['maxWidth'], height: op.params['maxHeight']);
//         break;
//       case Operation.crop:
//       // Need original dimensions; we approximate
//       // Since we don't have dimensions, we'll skip for simplicity
//         break;
//       case Operation.rotate90:
//         editor.rotate(90);
//         break;
//       case Operation.flipHorizontal:
//         editor.flip(flipHorizontal: true, flipVertical: false);
//         break;
//       case Operation.grayscale:
//         editor.grayscale();
//         break;
//       case Operation.blur:
//         editor.gaussianBlur(op.params['sigma']);
//         break;
//       case Operation.brightness:
//         editor.brightness(op.params['value'].toDouble());
//         break;
//       case Operation.contrast:
//         editor.contrast(op.params['value'].toDouble());
//         break;
//     // Saturation, hue, invert not directly supported
//       default:
//         break;
//     }
//
//     final result = await editor.output();
//     if (result != null) {
//       _currentBytes = result;
//     }
//   }
//
//   @override
//   Future<Uint8List?> getRenderedImage() async => _currentBytes;
//
//   @override
//   Future<void> dispose() async {}
//
//   @override
//   bool supports(Operation op) {
//     return [
//       Operation.resize,
//       Operation.resizeToFit,
//       Operation.rotate90,
//       Operation.flipHorizontal,
//       Operation.grayscale,
//       Operation.blur,
//       Operation.brightness,
//       Operation.contrast,
//     ].contains(op);
//   }
// }