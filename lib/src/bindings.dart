import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:ffi/ffi.dart';

/// Load Rust library optimized for each platform
final DynamicLibrary _lib = (() {
  if (Platform.isAndroid) return DynamicLibrary.open("libflutter_rust_http.so");
  if (Platform.isIOS) return DynamicLibrary.process();
  if (Platform.isLinux) return DynamicLibrary.open("libflutter_rust_http.so");
  if (Platform.isWindows) return DynamicLibrary.open("flutter_rust_http.dll");
  if (Platform.isMacOS) return DynamicLibrary.open("libflutter_rust_http.dylib");
  return DynamicLibrary.process();
})();

/// Rust Buffer struct
class Buffer extends Struct {
  external Pointer<Uint8> ptr;

  @Uint64()
  external int len;
}

/// FFI function signatures
typedef init_http_client_c = Int8 Function();
typedef execute_request_binary_c = Buffer Function(Pointer<Uint8> ptr, Uint64 len);
typedef execute_requests_batch_binary_c = Buffer Function(Pointer<Uint8> ptr, Uint64 len);
typedef free_buffer_c = Void Function(Pointer<Uint8> ptr, Uint64 len);
typedef shutdown_http_client_c = Void Function();

/// Dart-friendly typedefs
typedef InitHttpClient = bool Function();
typedef ExecuteRequestBinary = Buffer Function(Pointer<Uint8> ptr, int len);
typedef ExecuteRequestsBatchBinary = Buffer Function(Pointer<Uint8> ptr, int len);
typedef FreeBuffer = void Function(Pointer<Uint8> ptr, int len);
typedef ShutdownHttpClient = void Function();

/// Cached function pointers
class _FFICache {
  static late final int Function() _initHttpClientRaw;
  static late final ExecuteRequestBinary _executeRequestBinary;
  static late final ExecuteRequestsBatchBinary _executeRequestsBatchBinary;
  static late final FreeBuffer _freeBuffer;
  static late final ShutdownHttpClient _shutdownHttpClient;

  static bool _initialized = false;

  static void _ensureInitialized() {
    if (!_initialized) {
      _initHttpClientRaw = _lib.lookupFunction<init_http_client_c, int Function()>('init_http_client');
      _executeRequestBinary = _lib.lookupFunction<execute_request_binary_c, ExecuteRequestBinary>('execute_request_binary');
      _executeRequestsBatchBinary = _lib.lookupFunction<execute_requests_batch_binary_c, ExecuteRequestsBatchBinary>('execute_requests_batch_binary');
      _freeBuffer = _lib.lookupFunction<free_buffer_c, FreeBuffer>('free_buffer');
      _shutdownHttpClient = _lib.lookupFunction<shutdown_http_client_c, ShutdownHttpClient>('shutdown_http_client');
      _initialized = true;
    }
  }
}

/// Dart FFI wrappers
@pragma('vm:prefer-inline')
bool initHttpClient() {
  _FFICache._ensureInitialized();
  return _FFICache._initHttpClientRaw() != 0;
}

@pragma('vm:prefer-inline')
Buffer executeRequestBinary(Pointer<Uint8> ptr, int len) {
  _FFICache._ensureInitialized();
  return _FFICache._executeRequestBinary(ptr, len);
}

@pragma('vm:prefer-inline')
Buffer executeRequestsBatchBinary(Pointer<Uint8> ptr, int len) {
  _FFICache._ensureInitialized();
  return _FFICache._executeRequestsBatchBinary(ptr, len);
}

@pragma('vm:prefer-inline')
void freeBuffer(Pointer<Uint8> ptr, int len) {
  _FFICache._ensureInitialized();
  _FFICache._freeBuffer(ptr, len);
}

@pragma('vm:prefer-inline')
void shutdownHttpClient() {
  _FFICache._ensureInitialized();
  _FFICache._shutdownHttpClient();
}

/// Benchmarking helpers
class DartHttpBenchmark {
  /// Execute single request and print timings
  static Map<String, dynamic> measureRequest(Pointer<Uint8> ptr, int len) {
    final stopwatchTotal = Stopwatch()..start();

    // 1️⃣ FFI call
    final stopwatchFFI = Stopwatch()..start();
    final buffer = executeRequestBinary(ptr, len);
    stopwatchFFI.stop();

    // 2️⃣ Convert Rust buffer to Dart string
    final stopwatchParse = Stopwatch()..start();
    final bytes = buffer.ptr.asTypedList(buffer.len);
    final bodyStr = utf8.decode(bytes);
    stopwatchParse.stop();

    // 3️⃣ Free Rust buffer
    freeBuffer(buffer.ptr, buffer.len);

    stopwatchTotal.stop();

    final result = {
      'ffi_microseconds': stopwatchFFI.elapsedMicroseconds,
      'parse_microseconds': stopwatchParse.elapsedMicroseconds,
      'total_microseconds': stopwatchTotal.elapsedMicroseconds,
      'body_length': bytes.length,
      'body': bodyStr,
    };

    print('====== Dart HTTP Benchmark ======');
    print('FFI call: ${result['ffi_microseconds']} μs');
    print('Parsing: ${result['parse_microseconds']} μs');
    print('Total: ${result['total_microseconds']} μs');
    print('Response size: ${result['body_length']} bytes');
    print('================================');

    return result;
  }

  /// Execute batch requests and print aggregate statistics
  static void measureBatch(Pointer<Uint8> ptr, int len, int count) {
    final totalStopwatch = Stopwatch()..start();
    int totalBytes = 0;
    int totalFfiUs = 0;
    int totalParseUs = 0;

    for (int i = 0; i < count; i++) {
      final result = measureRequest(ptr, len);
      totalFfiUs += result['ffi_microseconds'] as int;
      totalParseUs += result['parse_microseconds'] as int;
      totalBytes += result['body_length'] as int;
    }

    totalStopwatch.stop();

    print('====== Dart HTTP Batch Benchmark ======');
    print('Total requests: $count');
    print('Total time: ${totalStopwatch.elapsedMilliseconds} ms');
    print('Average FFI call: ${totalFfiUs ~/ count} μs');
    print('Average parse: ${totalParseUs ~/ count} μs');
    print('Average total: ${totalStopwatch.elapsedMilliseconds * 1000 ~/ count} μs');
    print('Total data: ${totalBytes / 1024} KB');
    print('======================================');
  }
}
