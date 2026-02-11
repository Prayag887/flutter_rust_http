import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../main.dart';
import 'benchmark_result.dart';

class BenchmarkDashboard extends StatelessWidget {
  const BenchmarkDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Image Plugin Benchmark'),
        actions: [
          Consumer<BenchmarkViewModel>(
            builder: (_, vm, __) {
              if (vm.isRunning) {
                return Container(
                  margin: const EdgeInsets.all(16),
                  child: const CircularProgressIndicator(),
                );
              }
              return Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.play_arrow),
                    onPressed: vm.runBenchmarks,
                    tooltip: 'Run benchmarks',
                  ),
                  IconButton(
                    icon: const Icon(Icons.clear_all),
                    onPressed: vm.clearResults,
                    tooltip: 'Clear results',
                  ),
                ],
              );
            },
          ),
        ],
      ),
      body: Consumer<BenchmarkViewModel>(
        builder: (context, vm, child) {
          if (vm.isRunning) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Running benchmarks...'),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: 300,
                    child: LinearProgressIndicator(value: vm.progress),
                  ),
                  const SizedBox(height: 10),
                  Text('${(vm.progress * 100).toStringAsFixed(0)}%'),
                ],
              ),
            );
          }

          if (vm.results.isEmpty) {
            return const Center(
              child: Text('Tap play to start benchmarking'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: vm.results.length,
            itemBuilder: (context, index) {
              final result = vm.results[index];
              return BenchmarkResultCard(result: result);
            },
          );
        },
      ),
    );
  }
}

class BenchmarkResultCard extends StatelessWidget {
  final BenchmarkResult result;
  const BenchmarkResultCard({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final fastest = result.fastestPlugin;
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        title: Text(
          result.operationName,
          style: theme.textTheme.titleMedium,
        ),
        subtitle: fastest != null
            ? Text('Fastest: $fastest',
            style: TextStyle(color: theme.colorScheme.primary))
            : const Text('No supported plugins'),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: result.pluginTimes.entries.map((entry) {
                final plugin = entry.key;
                final duration = entry.value;
                final isFastest = fastest == plugin;

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          plugin,
                          style: TextStyle(
                            fontWeight: isFastest ? FontWeight.bold : null,
                            color: isFastest ? theme.colorScheme.primary : null,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          duration != null
                              ? '${duration.inMicroseconds / 1000} ms'
                              : 'N/A',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontWeight: isFastest ? FontWeight.bold : null,
                            color: isFastest ? theme.colorScheme.primary : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}