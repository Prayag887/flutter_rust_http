import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_rust_http_example/plugin_adapter.dart';

import 'benchmark_result.dart';
import 'flutter_image_compress_adapter.dart';
import 'image_editor_adapter.dart';
import 'image_package_adapter.dart';
import 'my_plugin_adapter.dart';
import 'operation.dart';

class BenchmarkService {
  static final BenchmarkService _instance = BenchmarkService._internal();
  factory BenchmarkService() => _instance;
  static BenchmarkService get instance => _instance;

  BenchmarkService._internal();

  static Future<void> initialize() async {
    // Preload test image
    final data = await rootBundle.load('assets/test_image.jpg');
    _testImageBytes = data.buffer.asUint8List();
  }

  static late Uint8List _testImageBytes;

  // List of plugins to benchmark
  final List<PluginAdapter> _plugins = [
    MyPluginAdapter(),
    ImagePackageAdapter(),
    FlutterImageCompressAdapter(),
    // ImageEditorAdapter(),
    // Add ImageCropperAdapter if desired
  ];

  // All operations to test
  final List<Operation> _operations = Operation.values;

  // Configuration
  final int _warmupRuns = 3;
  final int _benchmarkRuns = 10;

  Future<List<BenchmarkResult>> runAllBenchmarks({
    required void Function(double progress) onProgress,
  }) async {
    final results = <BenchmarkResult>[];

    // Initialize all plugins
    for (final plugin in _plugins) {
      await plugin.initialize();
    }

    int totalOps = _operations.length;
    int completed = 0;

    for (final op in _operations) {
      final pluginTimes = <String, Duration?>{};

      for (final plugin in _plugins) {
        if (!plugin.supports(op)) {
          pluginTimes[plugin.name] = null;
          continue;
        }

        // Load fresh image
        await plugin.loadImage(_testImageBytes);

        // Warmup
        for (int i = 0; i < _warmupRuns; i++) {
          await plugin.applyOperation(op);
          // Reset image after each warmup
          await plugin.loadImage(_testImageBytes);
        }

        // Benchmark
        final stopwatch = Stopwatch()..start();
        for (int i = 0; i < _benchmarkRuns; i++) {
          await plugin.applyOperation(op);
          // Reload original image before next run
          await plugin.loadImage(_testImageBytes);
        }
        stopwatch.stop();

        final avg = stopwatch.elapsed ~/ _benchmarkRuns;
        pluginTimes[plugin.name] = avg;
      }

      results.add(BenchmarkResult(
        operationName: op.displayName,
        pluginTimes: pluginTimes,
        timestamp: DateTime.now(),
      ));

      completed++;
      onProgress(completed / totalOps);
    }

    // Dispose all plugins
    for (final plugin in _plugins) {
      await plugin.dispose();
    }

    return results;
  }
}