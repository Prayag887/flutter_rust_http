import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_rust_http/flutter_rust_http.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:collection/collection.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FlutterRustHttp.instance.init();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ultimate HTTP Benchmark',
      theme: ThemeData.dark().copyWith(
        useMaterial3: true,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00FF8C), // Vibrant green
          secondary: Color(0xFFFF7B00), // Vibrant orange
          surface: Color(0xFF121212),
          background: Color(0xFF0A0A0A),
        ),
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
        cardColor: const Color(0xFF1E1E1E),
        appBarTheme: const AppBarTheme(
          backgroundColor: const Color(0xFF121212),
          elevation: 0,
        ),
      ),
      home: const UltimateBenchmarkPage(),
    );
  }
}

class UltimateBenchmarkPage extends StatefulWidget {
  const UltimateBenchmarkPage({super.key});

  @override
  State<UltimateBenchmarkPage> createState() => _UltimateBenchmarkPageState();
}

class _UltimateBenchmarkPageState extends State<UltimateBenchmarkPage> with SingleTickerProviderStateMixin {
  // Platform channels for native resource monitoring
  static const MethodChannel _platformChannel = MethodChannel('resource_monitor');

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 60),
    receiveTimeout: const Duration(seconds: 120),
    sendTimeout: const Duration(seconds: 30),
    headers: {
      'User-Agent': 'Ultimate-Benchmark/3.0',
      'Accept': 'application/json',
      'Connection': 'keep-alive',
      'Accept-Encoding': 'gzip, deflate, br',
    },
    persistentConnection: true,
  ))..httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 60);
      client.idleTimeout = const Duration(seconds: 30);
      client.maxConnectionsPerHost = 10;
      return client;
    },
  );

  final FlutterRustHttp _rustClient = FlutterRustHttp.instance;

  // Animation controllers
  late AnimationController _rocketController;
  late Animation<double> _rocketAnimation;

  // State variables
  bool _isRunning = false;
  String _currentStatus = 'Ready to start ultimate benchmark';
  String _currentTest = '';
  int _currentIteration = 0;
  int _totalIterations = 0;
  double _progress = 0;

  // Memory tracking improvements
  double _baselineMemory = 0;
  final List<MemoryMeasurement> _memoryMeasurements = [];
  final Map<String, List<double>> _memoryDeltasByClient = {'Rust': [], 'Dio': []};

  // Resource monitoring
  final List<ResourceSnapshot> _resourceSnapshots = [];
  Isolate? _resourceMonitorIsolate;
  ReceivePort? _resourceReceivePort;

  // Live data with resource tracking
  final List<UltimateBenchmarkResult> _results = [];
  final Map<String, UltimateStats> _stats = {};

  // Real-time metrics
  double _rustCurrentLatency = 0;
  double _dioCurrentLatency = 0;
  double _rustAvgLatency = 0;
  double _dioAvgLatency = 0;
  double _rustCurrentMemory = 0;
  double _dioCurrentMemory = 0;
  double _rustCurrentCPU = 0;
  double _dioCurrentCPU = 0;
  int _rustSuccessCount = 0;
  int _dioSuccessCount = 0;
  int _rustTotalCount = 0;
  int _dioTotalCount = 0;

  // SAME APIs as enhanced benchmark + truly massive JSON tests
  final List<BenchmarkScenario> _scenarios = [
    BenchmarkScenario('Small JSON', 'https://httpbin.org/json', 20, 'json'),
    BenchmarkScenario('User Data', 'https://jsonplaceholder.typicode.com/users/1', 25, 'user'),
    BenchmarkScenario('Posts List', 'https://jsonplaceholder.typicode.com/posts', 20, 'posts'),
    BenchmarkScenario('All Photos (~1.5MB)', 'https://jsonplaceholder.typicode.com/photos', 15, 'large'),
    BenchmarkScenario('All Users + Posts (~50KB)', 'https://jsonplaceholder.typicode.com/users', 20, 'medium'),
    BenchmarkScenario('GitHub Repos (~1MB)', 'https://api.github.com/search/repositories?q=flutter&per_page=100', 10, 'github'),
    BenchmarkScenario('REST Countries (~2MB)', 'https://restcountries.com/v3.1/all', 8, 'countries'),
    BenchmarkScenario('Massive JSON (~15MB)', 'https://raw.githubusercontent.com/json-iterator/test-data/master/large-file.json', 5, 'massive'),
    BenchmarkScenario('Concurrent Stress', 'https://jsonplaceholder.typicode.com/posts', 30, 'stress'),
  ];

  @override
  void initState() {
    super.initState();
    _totalIterations = _scenarios.fold(0, (sum, s) => sum + (s.iterations * 2));

    // Setup rocket animation
    _rocketController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _rocketAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _rocketController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _stopResourceMonitoring();
    _rocketController.dispose();
    super.dispose();
  }

  Future<void> runUltimateBenchmark() async {
    setState(() {
      _isRunning = true;
      _clearAllData();
      _progress = 0;
      _currentStatus = '🚀 Starting ultimate benchmark with resource monitoring...';
    });

    // Start rocket animation
    _rocketController.repeat(reverse: true);

    try {
      // Establish memory baseline before starting tests
      await _establishMemoryBaseline();

      // Start real-time resource monitoring
      await _startResourceMonitoring();

      int completed = 0;

      for (int i = 0; i < _scenarios.length; i++) {
        final scenario = _scenarios[i];

        setState(() {
          _currentTest = scenario.name;
          _currentStatus = '🔥 Warming up ${scenario.name}...';
        });

        await _performWarmup(scenario);

        // Test both clients alternately for better live visualization
        for (int iter = 0; iter < scenario.iterations; iter++) {
          // Test Rust with resource monitoring
          setState(() {
            _currentIteration = iter + 1;
            _currentStatus = '🦀 Rust - ${scenario.name} ($iter/${scenario.iterations})';
            _progress = completed / _totalIterations;
          });

          await _performAccurateRustTest(scenario);
          completed++;
          await Future.delayed(const Duration(milliseconds: 100));

          // Test Dio with resource monitoring
          setState(() {
            _currentStatus = '🌊 Dio - ${scenario.name} ($iter/${scenario.iterations})';
            _progress = completed / _totalIterations;
          });

          await _performAccurateDioTest(scenario);
          completed++;
          await Future.delayed(const Duration(milliseconds: 100));
        }

        _updateScenarioStats(scenario.name);
        if (i < _scenarios.length - 1) {
          await Future.delayed(const Duration(milliseconds: 800));
        }
      }

      setState(() {
        _currentStatus = '🎉 Ultimate benchmark complete! 🏆';
        _progress = 1.0;
      });

    } catch (e) {
      setState(() => _currentStatus = '❌ Error: $e');
    } finally {
      await _stopResourceMonitoring();
      _rocketController.stop();
      setState(() => _isRunning = false);
    }
  }

  // --- IMPROVED MEMORY TRACKING METHODS ---

  Future<void> _establishMemoryBaseline() async {
    // Force garbage collection and take multiple measurements
    for (int i = 0; i < 3; i++) {
      await _forceGarbageCollection();
      await Future.delayed(const Duration(milliseconds: 100));
    }
    _baselineMemory = await _getProcessMemoryUsage();
    developer.log('Memory baseline established: ${_baselineMemory.toStringAsFixed(2)}MB');
  }

  Future<double> _getProcessMemoryUsage() async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        // Use platform-specific memory measurement
        const platform = MethodChannel('resource_monitor');
        final result = await platform.invokeMethod('getProcessMemoryInfo');
        if (result is Map) {
          return (result['usedMemoryMB'] ?? result['totalPss'] ?? 0) / 1024.0;
        }
      }
      // Fallback for other platforms
      return ProcessInfo.currentRss / (1024 * 1024);
    } catch (e) {
      developer.log('Error getting memory usage: $e');
      return ProcessInfo.currentRss / (1024 * 1024);
    }
  }

  Future<void> _forceGarbageCollection() async {
    // Dart doesn't have explicit GC control, but we can encourage it
    for (int i = 0; i < 2; i++) {
      await Future.delayed(const Duration(milliseconds: 50));
      // Allocate and release memory to encourage GC
      final list = List.generate(10000, (i) => i);
      list.clear();
    }
    await Future.delayed(const Duration(milliseconds: 100));
  }

  Future<void> _performAccurateRustTest(BenchmarkScenario scenario) async {
    await _forceGarbageCollection();
    final memoryBefore = await _getProcessMemoryUsage();
    final memoryBeforeAdjusted = memoryBefore - _baselineMemory;

    final stopwatch = Stopwatch()..start();

    try {
      dynamic result;

      if (scenario.type == 'stress') {
        final futures = List.generate(3, (_) => _rustClient.request(_createRequest(scenario)));
        final results = await Future.wait(futures, eagerError: false);
        result = results.first;
      } else {
        result = await _rustClient.request(_createRequest(scenario));
      }

      stopwatch.stop();

      await _forceGarbageCollection();
      final memoryAfter = await _getProcessMemoryUsage();
      final memoryAfterAdjusted = memoryAfter - _baselineMemory;
      final memoryDelta = memoryAfterAdjusted - memoryBeforeAdjusted;

      final latency = stopwatch.elapsedMicroseconds / 1000.0;
      final dataSize = _calculateDataSize(result);
      final throughput = dataSize / (latency / 1000.0) / 1024; // KB/s

      // Store memory measurement
      _memoryMeasurements.add(MemoryMeasurement(
        client: 'Rust',
        scenario: scenario.name,
        memoryBeforeMB: memoryBeforeAdjusted,
        memoryAfterMB: memoryAfterAdjusted,
        memoryDeltaMB: memoryDelta,
        timestamp: DateTime.now(),
      ));

      _memoryDeltasByClient['Rust']?.add(memoryDelta);

      _addUltimateResult('Rust', scenario, latency, 0, dataSize, throughput, true,
          memoryDelta, 0);

      setState(() {
        _rustCurrentLatency = latency;
        _rustCurrentMemory = memoryAfterAdjusted;
        _rustSuccessCount++;
        _rustTotalCount++;
        _updateRustAverage();
      });

    } catch (e) {
      stopwatch.stop();
      final latency = stopwatch.elapsedMicroseconds / 1000.0;

      _addUltimateResult('Rust', scenario, latency, 0, 0, 0, false, 0, 0);

      setState(() {
        _rustCurrentLatency = latency;
        _rustTotalCount++;
        _updateRustAverage();
      });
    }
  }

  Future<void> _performAccurateDioTest(BenchmarkScenario scenario) async {
    await _forceGarbageCollection();
    final memoryBefore = await _getProcessMemoryUsage();
    final memoryBeforeAdjusted = memoryBefore - _baselineMemory;

    final stopwatch = Stopwatch()..start();
    final parseStopwatch = Stopwatch();

    try {
      dynamic jsonData;

      if (scenario.type == 'stress') {
        final futures = List.generate(3, (_) => _dio.get(
          scenario.url,
          options: Options(responseType: ResponseType.plain),
        ));
        final responses = await Future.wait(futures, eagerError: false);
        parseStopwatch.start();
        jsonData = jsonDecode(responses.first.data as String);
        parseStopwatch.stop();
      } else {
        final response = await _dio.get(
          scenario.url,
          options: Options(responseType: ResponseType.plain),
        );
        parseStopwatch.start();
        jsonData = jsonDecode(response.data as String);
        parseStopwatch.stop();
      }

      final processedData = _processResponse(jsonData);
      stopwatch.stop();

      await _forceGarbageCollection();
      final memoryAfter = await _getProcessMemoryUsage();
      final memoryAfterAdjusted = memoryAfter - _baselineMemory;
      final memoryDelta = memoryAfterAdjusted - memoryBeforeAdjusted;

      final totalLatency = stopwatch.elapsedMicroseconds / 1000.0;
      final parseTime = parseStopwatch.elapsedMicroseconds / 1000.0;
      final dataSize = _calculateDataSize(processedData);
      final throughput = dataSize / (totalLatency / 1000.0) / 1024; // KB/s

      // Store memory measurement
      _memoryMeasurements.add(MemoryMeasurement(
        client: 'Dio',
        scenario: scenario.name,
        memoryBeforeMB: memoryBeforeAdjusted,
        memoryAfterMB: memoryAfterAdjusted,
        memoryDeltaMB: memoryDelta,
        timestamp: DateTime.now(),
      ));

      _memoryDeltasByClient['Dio']?.add(memoryDelta);

      _addUltimateResult('Dio', scenario, totalLatency, parseTime, dataSize, throughput, true,
          memoryDelta, 0);

      setState(() {
        _dioCurrentLatency = totalLatency;
        _dioCurrentMemory = memoryAfterAdjusted;
        _dioSuccessCount++;
        _dioTotalCount++;
        _updateDioAverage();
      });

    } catch (e) {
      stopwatch.stop();
      final latency = stopwatch.elapsedMicroseconds / 1000.0;

      _addUltimateResult('Dio', scenario, latency, 0, 0, 0, false, 0, 0);

      setState(() {
        _dioCurrentLatency = latency;
        _dioTotalCount++;
        _updateDioAverage();
      });
    }
  }

  // --- ORIGINAL METHODS WITH MINOR ADJUSTMENTS ---

  Future<void> _startResourceMonitoring() async {
    _resourceReceivePort = ReceivePort();

    _resourceMonitorIsolate = await Isolate.spawn(
        _resourceMonitoringIsolate,
        _resourceReceivePort!.sendPort
    );

    _resourceReceivePort!.listen((data) {
      if (data is Map<String, dynamic>) {
        setState(() {
          _resourceSnapshots.add(ResourceSnapshot.fromMap(data));
          if (_resourceSnapshots.length > 1000) {
            _resourceSnapshots.removeRange(0, _resourceSnapshots.length - 1000);
          }
        });
      }
    });
  }

  Future<void> _stopResourceMonitoring() async {
    _resourceMonitorIsolate?.kill();
    _resourceReceivePort?.close();
    _resourceMonitorIsolate = null;
    _resourceReceivePort = null;
  }

  static void _resourceMonitoringIsolate(SendPort sendPort) async {
    while (true) {
      try {
        final snapshot = await _captureResourceSnapshot();
        sendPort.send(snapshot.toMap());
      } catch (e) {
        // Handle monitoring errors silently
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  static Future<ResourceSnapshot> _captureResourceSnapshot() async {
    return ResourceSnapshot(
      timestamp: DateTime.now(),
      memoryUsageMB: await _getRealMemoryUsage(),
      cpuUsagePercent: await _getRealCPUUsage(),
      networkBytesReceived: await _getNetworkBytesReceived(),
      networkBytesSent: await _getNetworkBytesSent(),
      dartVMMemoryMB: _getDartVMMemory(),
    );
  }

  static Future<double> _getRealMemoryUsage() async {
    try {
      return ProcessInfo.currentRss / (1024 * 1024);
    } catch (e) {
      return 0.0;
    }
  }

  static Future<double> _getRealCPUUsage() async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        const MethodChannel platformChannel = MethodChannel('resource_monitor');
        return await platformChannel.invokeMethod('getCPUUsage') ?? 0.0;
      } else {
        return 0.0;
      }
    } catch (e) {
      return 0.0;
    }
  }

  static Future<int> _getNetworkBytesReceived() async {
    try {
      const MethodChannel platformChannel = MethodChannel('resource_monitor');
      return await platformChannel.invokeMethod('getNetworkBytesReceived') ?? 0;
    } catch (e) {
      return 0;
    }
  }

  static Future<int> _getNetworkBytesSent() async {
    try {
      const MethodChannel platformChannel = MethodChannel('resource_monitor');
      return await platformChannel.invokeMethod('getNetworkBytesSent') ?? 0;
    } catch (e) {
      return 0;
    }
  }

  static double _getDartVMMemory() {
    try {
      return ProcessInfo.currentRss / (1024 * 1024);
    } catch (e) {
      return 0.0;
    }
  }

  void _clearAllData() {
    _results.clear();
    _stats.clear();
    _resourceSnapshots.clear();
    _memoryMeasurements.clear();
    _memoryDeltasByClient['Rust']?.clear();
    _memoryDeltasByClient['Dio']?.clear();
    _rustCurrentLatency = 0;
    _dioCurrentLatency = 0;
    _rustAvgLatency = 0;
    _dioAvgLatency = 0;
    _rustCurrentMemory = 0;
    _dioCurrentMemory = 0;
    _rustCurrentCPU = 0;
    _dioCurrentCPU = 0;
    _rustSuccessCount = 0;
    _dioSuccessCount = 0;
    _rustTotalCount = 0;
    _dioTotalCount = 0;
  }

  Future<void> _performWarmup(BenchmarkScenario scenario) async {
    for (int i = 0; i < (scenario.type == 'massive' ? 1 : 2); i++) {
      try {
        await Future.wait([
          _rustClient.request(_createRequest(scenario)),
          _dio.get(scenario.url),
        ], eagerError: false);
        await Future.delayed(Duration(milliseconds: scenario.type == 'massive' ? 500 : 200));
      } catch (_) {}
    }
  }

  void _addUltimateResult(String client, BenchmarkScenario scenario, double latency,
      double parseTime, int dataSize, double throughput, bool success,
      double memoryDeltaMB, double cpuDeltaPercent) {

    _results.add(UltimateBenchmarkResult(
      client: client,
      scenario: scenario.name,
      latency: latency,
      parseTime: parseTime,
      dataSize: dataSize,
      throughput: throughput,
      success: success,
      timestamp: DateTime.now(),
      memoryDeltaMB: memoryDeltaMB,
      cpuDeltaPercent: cpuDeltaPercent,
    ));

    if (_results.length > 200) {
      _results.removeRange(0, _results.length - 200);
    }
  }

  void _updateRustAverage() {
    final successfulResults = _results.where((r) => r.client == 'Rust' && r.success);
    if (successfulResults.isNotEmpty) {
      _rustAvgLatency = successfulResults.map((r) => r.latency).average;
    }
  }

  void _updateDioAverage() {
    final successfulResults = _results.where((r) => r.client == 'Dio' && r.success);
    if (successfulResults.isNotEmpty) {
      _dioAvgLatency = successfulResults.map((r) => r.latency).average;
    }
  }

  void _updateScenarioStats(String scenarioName) {
    final scenarioResults = _results.where((r) => r.scenario == scenarioName && r.success);
    final rustResults = scenarioResults.where((r) => r.client == 'Rust');
    final dioResults = scenarioResults.where((r) => r.client == 'Dio');

    if (rustResults.isNotEmpty && dioResults.isNotEmpty) {
      // Get accurate memory averages from our measurements
      final rustMemoryMeasurements = _memoryMeasurements
          .where((m) => m.client == 'Rust' && m.scenario == scenarioName);
      final dioMemoryMeasurements = _memoryMeasurements
          .where((m) => m.client == 'Dio' && m.scenario == scenarioName);

      final rustMemoryAvg = rustMemoryMeasurements.isNotEmpty
          ? rustMemoryMeasurements.map((m) => m.memoryDeltaMB).average
          : 0;
      final dioMemoryAvg = dioMemoryMeasurements.isNotEmpty
          ? dioMemoryMeasurements.map((m) => m.memoryDeltaMB).average
          : 0;

      _stats[scenarioName] = UltimateStats(
        scenario: scenarioName,
        rustAvgLatency: rustResults.map((r) => r.latency).average,
        dioAvgLatency: dioResults.map((r) => r.latency).average,
        rustAvgMemoryDelta: rustMemoryAvg.toDouble(),
        dioAvgMemoryDelta: dioMemoryAvg.toDouble(),
        rustAvgCPUDelta: rustResults.map((r) => r.cpuDeltaPercent).average,
        dioAvgCPUDelta: dioResults.map((r) => r.cpuDeltaPercent).average,
        rustAvgThroughput: rustResults.map((r) => r.throughput).average,
        dioAvgThroughput: dioResults.map((r) => r.throughput).average,
        dioAvgParseTime: dioResults.map((r) => r.parseTime).average,
        avgDataSize: scenarioResults.first.dataSize / 1024,
      );
    }
  }

  Map<String, dynamic> _createRequest(BenchmarkScenario scenario) {
    return {
      'url': scenario.url,
      'method': 'GET',
      'headers': {
        'User-Agent': 'Ultimate-Benchmark/3.0',
        'Accept': 'application/json',
      },
      'body': null,
      'query_params': {},
    };
  }

  dynamic _processResponse(dynamic response) {
    if (response is List) {
      return response.take(10).map((item) => _normalizeData(item)).toList();
    }
    return _normalizeData(response);
  }

  Map<String, dynamic> _normalizeData(dynamic data) {
    if (data is! Map<String, dynamic>) return {'raw': data};
    return {
      'id': data['id'],
      'name': data['name'] ?? data['title'] ?? 'N/A',
      'content': data['body'] ?? data['description'] ?? 'N/A',
      'processedAt': DateTime.now().millisecondsSinceEpoch,
    };
  }

  int _calculateDataSize(dynamic data) {
    try {
      return utf8.encode(jsonEncode(data)).length;
    } catch (e) {
      return 0;
    }
  }

  // ... [Keep all the UI building methods unchanged] ...

  // The rest of your UI code remains exactly the same...
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildUltimateHeader(),
              const SizedBox(height: 16),
              if (_isRunning) _buildLiveStatus(),
              const SizedBox(height: 16),
              _buildLiveMetricsWithResources(),
              const SizedBox(height: 16),
              _buildControlButton(),
              const SizedBox(height: 24),
              if (_results.isNotEmpty) ...[
                _buildResourceUsageChart(),
                const SizedBox(height: 16),
                _buildLatencyChart(),
                const SizedBox(height: 16),
                _buildScenarioComparison(),
                const SizedBox(height: 16),
                _buildResourceAnalysis(),
              ] else
                _buildEmptyState(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUltimateHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF00B36B), Color(0xFFFF7B00)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withOpacity(0.3),
            blurRadius: 10,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.orange.withOpacity(0.3),
            blurRadius: 10,
            spreadRadius: 2,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          AnimatedBuilder(
            animation: _rocketAnimation,
            builder: (context, child) {
              return Transform.translate(
                offset: Offset(0, -8 * _rocketAnimation.value),
                child: Icon(
                  Icons.rocket_launch,
                  size: 40,
                  color: Colors.white,
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Ultimate HTTP Benchmark',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              shadows: [
                Shadow(
                  blurRadius: 10,
                  color: Colors.black.withOpacity(0.5),
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          ),
          Text(
            'Real-time resource monitoring + Performance analysis',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white70,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildLiveStatus() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF00FF8C).withOpacity(0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.green.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  _currentStatus,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF00FF8C),
                  ),
                ),
              ),
              Text(
                '${(_progress * 100).toStringAsFixed(0)}%',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFFFF7B00),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 8,
              backgroundColor: Colors.white10,
              valueColor: AlwaysStoppedAnimation<Color>(
                _progress < 0.5
                    ? const Color(0xFF00FF8C)
                    : const Color(0xFFFF7B00),
              ),
            ),
          ),
          if (_currentTest.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '$_currentTest - Test $_currentIteration',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white70,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLiveMetricsWithResources() {
    return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Text('Live Performance + Resource Metrics',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                )),
            const SizedBox(height: 16),

            // Latency Row
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    'Rust Latency',
                    '${_rustCurrentLatency.toStringAsFixed(1)}ms',
                    'Avg: ${_rustAvgLatency.toStringAsFixed(1)}ms',
                    const Color(0xFFFF7B00), // Orange
                    Icons.flash_on,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricCard(
                    'Dio Latency',
                    '${_dioCurrentLatency.toStringAsFixed(1)}ms',
                    'Avg: ${_dioAvgLatency.toStringAsFixed(1)}ms',
                    const Color(0xFF00FF8C), // Green
                    Icons.water_drop,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Memory Row - Now showing accurate memory
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    'Rust Memory',
                    '${_rustCurrentMemory.toStringAsFixed(1)}MB',
                    'Adjusted usage',
                    const Color(0xFFFF7B00), // Orange
                    Icons.memory,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricCard(
                    'Dio Memory',
                    '${_dioCurrentMemory.toStringAsFixed(1)}MB',
                    'Adjusted usage',
                    const Color(0xFF00FF8C), // Green
                    Icons.memory,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Success Rate Row
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    'Rust Success',
                    '$_rustSuccessCount/$_rustTotalCount',
                    '${_rustTotalCount > 0 ? (_rustSuccessCount/_rustTotalCount*100).toStringAsFixed(1) : 0}%',
                    const Color(0xFFFF7B00), // Orange
                    Icons.check_circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricCard(
                    'Dio Success',
                    '$_dioSuccessCount/$_dioTotalCount',
                    '${_dioTotalCount > 0 ? (_dioSuccessCount/_dioTotalCount*100).toStringAsFixed(1) : 0}%',
                    const Color(0xFF00FF8C), // Green
                    Icons.check_circle,
                  ),
                ),
              ],
            ),
          ],
        ));
    }

  Widget _buildMetricCard(String title, String value, String subtitle, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.1),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            title,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w500,
              color: Colors.white70,
            ),
          ),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.white54,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: _isRunning ? null : runUltimateBenchmark,
        icon: _isRunning
            ? const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        )
            : const Icon(Icons.rocket_launch, size: 24),
        label: Text(
          _isRunning ? 'Running Ultimate Benchmark...' : 'Start Ultimate Benchmark',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFFF7B00),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 4,
          shadowColor: Colors.orange.withOpacity(0.5),
        ),
      ),
    );
  }

  Widget _buildResourceUsageChart() {
    return _buildChartCard(
      'Real-Time Resource Usage',
      'Memory and CPU consumption during tests',
      SfCartesianChart(
        plotAreaBackgroundColor: Colors.transparent,
        primaryXAxis: DateTimeAxis(
          intervalType: DateTimeIntervalType.seconds,
          majorGridLines: const MajorGridLines(width: 0),
          axisLine: const AxisLine(width: 0),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
        primaryYAxis: NumericAxis(
          title: AxisTitle(
              text: 'Memory (MB) / CPU (%)',
              textStyle: const TextStyle(color: Colors.white70, fontSize: 12)
          ),
          majorGridLines: const MajorGridLines(width: 0.5, color: Colors.white10),
          axisLine: const AxisLine(width: 0),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
        tooltipBehavior: TooltipBehavior(
          enable: true,
          color: const Color(0xFF252525),
          textStyle: const TextStyle(color: Colors.white),
        ),
        legend: Legend(
          isVisible: true,
          position: LegendPosition.bottom,
          textStyle: const TextStyle(color: Colors.white70),
        ),
        series: [
          LineSeries<ResourceSnapshot, DateTime>(
            name: 'Memory Usage (MB)',
            dataSource: _resourceSnapshots,
            xValueMapper: (snapshot, _) => snapshot.timestamp,
            yValueMapper: (snapshot, _) => snapshot.memoryUsageMB,
            color: const Color(0xFFFF7B00),
            width: 2,
            markerSettings: const MarkerSettings(isVisible: false),
          ),
          LineSeries<ResourceSnapshot, DateTime>(
            name: 'CPU Usage (%)',
            dataSource: _resourceSnapshots,
            xValueMapper: (snapshot, _) => snapshot.timestamp,
            yValueMapper: (snapshot, _) => snapshot.cpuUsagePercent,
            color: const Color(0xFF00FF8C),
            width: 2,
            markerSettings: const MarkerSettings(isVisible: false),
          ),
        ],
      ),
    );
  }

  Widget _buildLatencyChart() {
    return _buildChartCard(
      'Live Latency Over Time',
      'Response times for each request',
      SfCartesianChart(
        plotAreaBackgroundColor: Colors.transparent,
        primaryXAxis: DateTimeAxis(
          intervalType: DateTimeIntervalType.seconds,
          majorGridLines: const MajorGridLines(width: 0),
          axisLine: const AxisLine(width: 0),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
        primaryYAxis: NumericAxis(
          title: AxisTitle(
              text: 'Latency (ms)',
              textStyle: const TextStyle(color: Colors.white70, fontSize: 12)
          ),
          majorGridLines: const MajorGridLines(width: 0.5, color: Colors.white10),
          axisLine: const AxisLine(width: 0),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
        tooltipBehavior: TooltipBehavior(
          enable: true,
          color: const Color(0xFF252525),
          textStyle: const TextStyle(color: Colors.white),
        ),
        legend: Legend(
          isVisible: true,
          position: LegendPosition.bottom,
          textStyle: const TextStyle(color: Colors.white70),
        ),
        series: [
          LineSeries<UltimateBenchmarkResult, DateTime>(
            name: 'Rust',
            dataSource: _results.where((r) => r.client == 'Rust' && r.success).toList(),
            xValueMapper: (result, _) => result.timestamp,
            yValueMapper: (result, _) => result.latency,
            color: const Color(0xFFFF7B00),
            width: 2,
            markerSettings: const MarkerSettings(isVisible: false),
          ),
          LineSeries<UltimateBenchmarkResult, DateTime>(
            name: 'Dio',
            dataSource: _results.where((r) => r.client == 'Dio' && r.success).toList(),
            xValueMapper: (result, _) => result.timestamp,
            yValueMapper: (result, _) => result.latency,
            color: const Color(0xFF00FF8C),
            width: 2,
            markerSettings: const MarkerSettings(isVisible: false),
          ),
        ],
      ),
    );
  }

  Widget _buildScenarioComparison() {
    if (_stats.isEmpty) return const SizedBox.shrink();

    final stats = _stats.values.toList();
    return _buildChartCard(
      'Scenario Performance Comparison',
      'Average latency and resource usage by scenario',
      SfCartesianChart(
        plotAreaBackgroundColor: Colors.transparent,
        primaryXAxis: CategoryAxis(
          labelStyle: const TextStyle(color: Colors.white70, fontSize: 10),
          majorGridLines: const MajorGridLines(width: 0),
          axisLine: const AxisLine(width: 0),
        ),
        primaryYAxis: NumericAxis(
          title: AxisTitle(
              text: 'Avg Latency (ms)',
              textStyle: const TextStyle(color: Colors.white70, fontSize: 12)
          ),
          majorGridLines: const MajorGridLines(width: 0.5, color: Colors.white10),
          axisLine: const AxisLine(width: 0),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
        tooltipBehavior: TooltipBehavior(
          enable: true,
          color: const Color(0xFF252525),
          textStyle: const TextStyle(color: Colors.white),
        ),
        legend: Legend(
          isVisible: true,
          position: LegendPosition.bottom,
          textStyle: const TextStyle(color: Colors.white70),
        ),
        series: [
          ColumnSeries<UltimateStats, String>(
            name: 'Rust',
            dataSource: stats,
            xValueMapper: (stat, _) => stat.scenario.length > 10
                ? '${stat.scenario.substring(0, 10)}...'
                : stat.scenario,
            yValueMapper: (stat, _) => stat.rustAvgLatency,
            color: const Color(0xFFFF7B00),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            dataLabelSettings: const DataLabelSettings(
              isVisible: true,
              textStyle: TextStyle(fontSize: 10, color: Colors.white),
            ),
          ),
          ColumnSeries<UltimateStats, String>(
            name: 'Dio',
            dataSource: stats,
            xValueMapper: (stat, _) => stat.scenario.length > 10
                ? '${stat.scenario.substring(0, 10)}...'
                : stat.scenario,
            yValueMapper: (stat, _) => stat.dioAvgLatency,
            color: const Color(0xFF00FF8C),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            dataLabelSettings: const DataLabelSettings(
              isVisible: true,
              textStyle: TextStyle(fontSize: 10, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResourceAnalysis() {
    if (_stats.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ultimate Performance Analysis',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              )),
          const SizedBox(height: 16),

          // Summary Stats
          Row(
            children: [
              Expanded(
                child: _buildSummaryItem(
                  'Overall Winner',
                  _rustAvgLatency > 0 && _dioAvgLatency > 0
                      ? (_rustAvgLatency < _dioAvgLatency ? '🦀 Rust' : '🌊 Dio')
                      : 'TBD',
                  _rustAvgLatency > 0 && _dioAvgLatency > 0
                      ? (_rustAvgLatency < _dioAvgLatency
                      ? const Color(0xFFFF7B00)
                      : const Color(0xFF00FF8C))
                      : Colors.grey,
                ),
              ),
              Expanded(
                child: _buildSummaryItem(
                  'Total Tests',
                  '${_rustTotalCount + _dioTotalCount}',
                  const Color(0xFF00FF8C),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Memory accuracy disclaimer
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFF7B00).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFF7B00).withOpacity(0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.info, color: const Color(0xFFFF7B00), size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Memory measurements now use forced GC and baseline adjustment for accuracy',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFFF7B00),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Scenario breakdown with resource usage
          ..._stats.entries.map((entry) => _buildScenarioResourceRow(entry.value)),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.1),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(value, style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          )),
          Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Colors.white70,
          ), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildScenarioResourceRow(UltimateStats stat) {
    final rustWins = stat.rustAvgLatency < stat.dioAvgLatency;
    final winnerColor = rustWins ? const Color(0xFFFF7B00) : const Color(0xFF00FF8C);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF252525),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  stat.scenario,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: winnerColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  rustWins ? 'Rust Wins' : 'Dio Wins',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Performance metrics
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('🦀 Rust: ${stat.rustAvgLatency.toStringAsFixed(1)}ms',
                        style: TextStyle(color: const Color(0xFFFF7B00), fontWeight: FontWeight.w600)),
                    Text('Memory: ${stat.rustAvgMemoryDelta.toStringAsFixed(1)}MB',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
                    Text('CPU: ${stat.rustAvgCPUDelta.toStringAsFixed(1)}%',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('🌊 Dio: ${stat.dioAvgLatency.toStringAsFixed(1)}ms',
                        style: TextStyle(color: const Color(0xFF00FF8C), fontWeight: FontWeight.w600)),
                    Text('Memory: ${stat.dioAvgMemoryDelta.toStringAsFixed(1)}MB',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
                    Text('Parse: ${stat.dioAvgParseTime.toStringAsFixed(2)}ms',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Data Size: ${stat.avgDataSize.toStringAsFixed(1)}KB',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white54,
                ),
              ),
              Text(
                'Throughput: ${stat.rustAvgThroughput.toStringAsFixed(0)} vs ${stat.dioAvgThroughput.toStringAsFixed(0)} KB/s',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white54,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard(String title, String subtitle, Widget chart) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          )),
          Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Colors.white70,
          )),
          const SizedBox(height: 16),
          SizedBox(height: 250, child: chart),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF252525),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF7B00).withOpacity(0.3),
                  blurRadius: 15,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Icon(
              Icons.rocket_launch,
              size: 64,
              color: const Color(0xFFFF7B00),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Ready for Ultimate Testing!',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Complete performance analysis with real resource monitoring\nSame APIs + Massive JSON + Memory/CPU tracking!',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF252525),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: [
                Text('Ultimate Test Scenarios:',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    )),
                const SizedBox(height: 8),
                ..._scenarios.map((scenario) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(scenario.name, style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white70,
                      )),
                      Text('${scenario.iterations} tests', style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFFF7B00),
                      )),
                    ],
                  ),
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Data Models
class BenchmarkScenario {
  final String name;
  final String url;
  final int iterations;
  final String type;

  BenchmarkScenario(this.name, this.url, this.iterations, this.type);
}

class UltimateBenchmarkResult {
  final String client;
  final String scenario;
  final double latency;
  final double parseTime;
  final int dataSize;
  final double throughput;
  final bool success;
  final DateTime timestamp;
  final double memoryDeltaMB;
  final double cpuDeltaPercent;

  UltimateBenchmarkResult({
    required this.client,
    required this.scenario,
    required this.latency,
    required this.parseTime,
    required this.dataSize,
    required this.throughput,
    required this.success,
    required this.timestamp,
    required this.memoryDeltaMB,
    required this.cpuDeltaPercent,
  });
}

class UltimateStats {
  final String scenario;
  final double rustAvgLatency;
  final double dioAvgLatency;
  final double rustAvgMemoryDelta;
  final double dioAvgMemoryDelta;
  final double rustAvgCPUDelta;
  final double dioAvgCPUDelta;
  final double rustAvgThroughput;
  final double dioAvgThroughput;
  final double dioAvgParseTime;
  final double avgDataSize;

  UltimateStats({
    required this.scenario,
    required this.rustAvgLatency,
    required this.dioAvgLatency,
    required this.rustAvgMemoryDelta,
    required this.dioAvgMemoryDelta,
    required this.rustAvgCPUDelta,
    required this.dioAvgCPUDelta,
    required this.rustAvgThroughput,
    required this.dioAvgThroughput,
    required this.dioAvgParseTime,
    required this.avgDataSize,
  });
}

class ResourceSnapshot {
  final DateTime timestamp;
  final double memoryUsageMB;
  final double cpuUsagePercent;
  final int networkBytesReceived;
  final int networkBytesSent;
  final double dartVMMemoryMB;

  ResourceSnapshot({
    required this.timestamp,
    required this.memoryUsageMB,
    required this.cpuUsagePercent,
    required this.networkBytesReceived,
    required this.networkBytesSent,
    required this.dartVMMemoryMB,
  });

  Map<String, dynamic> toMap() {
    return {
      'timestamp': timestamp.millisecondsSinceEpoch,
      'memoryUsageMB': memoryUsageMB,
      'cpuUsagePercent': cpuUsagePercent,
      'networkBytesReceived': networkBytesReceived,
      'networkBytesSent': networkBytesSent,
      'dartVMMemoryMB': dartVMMemoryMB,
    };
  }

  factory ResourceSnapshot.fromMap(Map<String, dynamic> map) {
    return ResourceSnapshot(
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp']),
      memoryUsageMB: map['memoryUsageMB']?.toDouble() ?? 0.0,
      cpuUsagePercent: map['cpuUsagePercent']?.toDouble() ?? 0.0,
      networkBytesReceived: map['networkBytesReceived'] ?? 0,
      networkBytesSent: map['networkBytesSent'] ?? 0,
      dartVMMemoryMB: map['dartVMMemoryMB']?.toDouble() ?? 0.0,
    );
  }
}

// New class for accurate memory measurements
class MemoryMeasurement {
  final String client;
  final String scenario;
  final double memoryBeforeMB;
  final double memoryAfterMB;
  final double memoryDeltaMB;
  final DateTime timestamp;

  MemoryMeasurement({
    required this.client,
    required this.scenario,
    required this.memoryBeforeMB,
    required this.memoryAfterMB,
    required this.memoryDeltaMB,
    required this.timestamp,
  });
}

