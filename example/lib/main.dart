import 'package:flutter/material.dart';
import 'package:flutter_rust_http/flutter_rust_http.dart';
import 'package:provider/provider.dart';
import 'benchmark_dashboard.dart';
import 'benchmark_result.dart';
import 'benchmark_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BenchmarkService.initialize();
  await ImageClient.initialize();
  runApp(const BenchmarkApp());
}

class BenchmarkApp extends StatelessWidget {
  const BenchmarkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Image Plugin Benchmark',
      theme: ThemeData.dark(useMaterial3: true),
      home: ChangeNotifierProvider(
        create: (_) => BenchmarkViewModel(),
        child: const BenchmarkDashboard(),
      ),
    );
  }
}

class BenchmarkViewModel extends ChangeNotifier {
  final BenchmarkService _service = BenchmarkService.instance;
  List<BenchmarkResult> results = [];
  bool isRunning = false;
  double progress = 0.0;

  Future<void> runBenchmarks() async {
    isRunning = true;
    progress = 0.0;
    notifyListeners();

    results = await BenchmarkService.instance.runAllBenchmarks(
      onProgress: (p) {
        progress = p;
        notifyListeners();
      },
    );

    isRunning = false;
    notifyListeners();
  }

  void clearResults() {
    results.clear();
    notifyListeners();
  }
}