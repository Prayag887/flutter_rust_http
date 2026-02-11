import 'dart:typed_data';
import 'operation.dart';

abstract class PluginAdapter {
  String get name;
  Future<void> initialize();
  Future<void> loadImage(Uint8List bytes);
  Future<void> applyOperation(Operation op);
  Future<Uint8List?> getRenderedImage(); // optional, to force computation
  Future<void> dispose();
  bool supports(Operation op); // some plugins lack certain ops
}