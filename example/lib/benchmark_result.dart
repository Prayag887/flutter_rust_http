import 'package:flutter/foundation.dart';

@immutable
class BenchmarkResult {
  final String operationName;
  final Map<String, Duration?> pluginTimes; // plugin name -> avg duration (null = unsupported)
  final DateTime timestamp;

  const BenchmarkResult({
    required this.operationName,
    required this.pluginTimes,
    required this.timestamp,
  });

  // Helper to get fastest plugin
  String? get fastestPlugin {
    final valid = pluginTimes.entries
        .where((e) => e.value != null)
        .toList();
    if (valid.isEmpty) return null;
    valid.sort((a, b) => a.value!.compareTo(b.value!));
    return valid.first.key;
  }

  Map<String, dynamic> toJson() => {
    'operation': operationName,
    'timestamp': timestamp.toIso8601String(),
    'pluginTimes': pluginTimes.map((k, v) => MapEntry(k, v?.inMicroseconds)),
  };
}