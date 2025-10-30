import 'dart:ffi';
import 'dart:io';
import 'dart:convert';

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

/// Rust BufferCap struct (for zero-copy buffers)
class BufferCap extends Struct {
  external Pointer<Uint8> ptr;

  @Uint64()
  external int len;

  @Uint64()
  external int cap;
}

/// Completion callback signature
typedef CompletionCallback = Void Function(
    Uint64 token,
    Pointer<Uint8> ptr,
    Uint64 len,
    );
typedef CompletionCallbackDart = void Function(
    int token,
    Pointer<Uint8> ptr,
    int len,
    );

/// FFI function signatures - C side (exact match with Rust)
typedef init_http_client_c = Int8 Function();
typedef poll_completions_c = Uint64 Function(
    Pointer<NativeFunction<CompletionCallback>> callback,
    Uint64 max_completions
    );
typedef has_pending_completions_c = Int8 Function();
typedef pending_completions_count_c = Uint64 Function();
typedef allocate_request_buffer_c = BufferCap Function(Uint64 capacity);
typedef set_buffer_len_c = Void Function(Pointer<Uint8> ptr, Uint64 len, Uint64 cap);
typedef execute_request_binary_async_c = Int8 Function(Pointer<Uint8> ptr, Uint64 len, Uint64 cap, Uint64 completion_token);
typedef execute_requests_batch_binary_async_c = Int8 Function(Pointer<Uint8> ptr, Uint64 len, Uint64 cap, Uint64 completion_token);
typedef execute_request_binary_c = Buffer Function(Pointer<Uint8> ptr, Uint64 len);
typedef execute_requests_batch_binary_c = Buffer Function(Pointer<Uint8> ptr, Uint64 len);
typedef free_buffer_with_capacity_c = Void Function(Pointer<Uint8> ptr, Uint64 len, Uint64 cap);
typedef free_buffer_c = Void Function(Pointer<Uint8> ptr, Uint64 len);
typedef shutdown_http_client_c = Void Function();

/// Dart-friendly typedefs
typedef InitHttpClient = int Function();
typedef PollCompletions = int Function(
    Pointer<NativeFunction<CompletionCallback>> callback,
    int maxCompletions
    );
typedef HasPendingCompletions = int Function();
typedef PendingCompletionsCount = int Function();
typedef AllocateRequestBuffer = BufferCap Function(int capacity);
typedef SetBufferLen = void Function(Pointer<Uint8> ptr, int len, int cap);
typedef ExecuteRequestBinaryAsync = int Function(Pointer<Uint8> ptr, int len, int cap, int completion_token);
typedef ExecuteRequestsBatchBinaryAsync = int Function(Pointer<Uint8> ptr, int len, int cap, int completion_token);
typedef ExecuteRequestBinary = Buffer Function(Pointer<Uint8> ptr, int len);
typedef ExecuteRequestsBatchBinary = Buffer Function(Pointer<Uint8> ptr, int len);
typedef FreeBufferWithCapacity = void Function(Pointer<Uint8> ptr, int len, int cap);
typedef FreeBuffer = void Function(Pointer<Uint8> ptr, int len);
typedef ShutdownHttpClient = void Function();

/// Cached function pointers
class _FFICache {
  static late final InitHttpClient _initHttpClient;
  static late final PollCompletions _pollCompletions;
  static late final HasPendingCompletions _hasPendingCompletions;
  static late final PendingCompletionsCount _pendingCompletionsCount;
  static late final AllocateRequestBuffer _allocateRequestBuffer;
  static late final SetBufferLen _setBufferLen;
  static late final ExecuteRequestBinaryAsync _executeRequestBinaryAsync;
  static late final ExecuteRequestsBatchBinaryAsync _executeRequestsBatchBinaryAsync;
  static late final ExecuteRequestBinary _executeRequestBinary;
  static late final ExecuteRequestsBatchBinary _executeRequestsBatchBinary;
  static late final FreeBufferWithCapacity _freeBufferWithCapacity;
  static late final FreeBuffer _freeBuffer;
  static late final ShutdownHttpClient _shutdownHttpClient;

  static bool _initialized = false;

  static void _ensureInitialized() {
    if (!_initialized) {
      _initHttpClient = _lib.lookupFunction<init_http_client_c, InitHttpClient>('init_http_client');
      _pollCompletions = _lib.lookupFunction<poll_completions_c, PollCompletions>('poll_completions');
      _hasPendingCompletions = _lib.lookupFunction<has_pending_completions_c, HasPendingCompletions>('has_pending_completions');
      _pendingCompletionsCount = _lib.lookupFunction<pending_completions_count_c, PendingCompletionsCount>('pending_completions_count');
      _allocateRequestBuffer = _lib.lookupFunction<allocate_request_buffer_c, AllocateRequestBuffer>('allocate_request_buffer');
      _setBufferLen = _lib.lookupFunction<set_buffer_len_c, SetBufferLen>('set_buffer_len');
      _executeRequestBinaryAsync = _lib.lookupFunction<execute_request_binary_async_c, ExecuteRequestBinaryAsync>('execute_request_binary_async');
      _executeRequestsBatchBinaryAsync = _lib.lookupFunction<execute_requests_batch_binary_async_c, ExecuteRequestsBatchBinaryAsync>('execute_requests_batch_binary_async');
      _executeRequestBinary = _lib.lookupFunction<execute_request_binary_c, ExecuteRequestBinary>('execute_request_binary');
      _executeRequestsBatchBinary = _lib.lookupFunction<execute_requests_batch_binary_c, ExecuteRequestsBatchBinary>('execute_requests_batch_binary');
      _freeBufferWithCapacity = _lib.lookupFunction<free_buffer_with_capacity_c, FreeBufferWithCapacity>('free_buffer_with_capacity');
      _freeBuffer = _lib.lookupFunction<free_buffer_c, FreeBuffer>('free_buffer');
      _shutdownHttpClient = _lib.lookupFunction<shutdown_http_client_c, ShutdownHttpClient>('shutdown_http_client');
      _initialized = true;
    }
  }
}

/// Dart FFI wrappers with bool conversion
@pragma('vm:prefer-inline')
bool initHttpClient() {
  _FFICache._ensureInitialized();
  return _FFICache._initHttpClient() != 0;
}

@pragma('vm:prefer-inline')
int pollCompletions(Pointer<NativeFunction<CompletionCallback>> callback, int maxCompletions) {
  _FFICache._ensureInitialized();
  return _FFICache._pollCompletions(callback, maxCompletions);
}

@pragma('vm:prefer-inline')
bool hasPendingCompletions() {
  _FFICache._ensureInitialized();
  return _FFICache._hasPendingCompletions() != 0;
}

@pragma('vm:prefer-inline')
int pendingCompletionsCount() {
  _FFICache._ensureInitialized();
  return _FFICache._pendingCompletionsCount();
}

@pragma('vm:prefer-inline')
BufferCap allocateRequestBuffer(int capacity) {
  _FFICache._ensureInitialized();
  return _FFICache._allocateRequestBuffer(capacity);
}

@pragma('vm:prefer-inline')
void setBufferLen(Pointer<Uint8> ptr, int len, int cap) {
  _FFICache._ensureInitialized();
  _FFICache._setBufferLen(ptr, len, cap);
}

@pragma('vm:prefer-inline')
bool executeRequestBinaryAsync(Pointer<Uint8> ptr, int len, int cap, int completionToken) {
  _FFICache._ensureInitialized();
  return _FFICache._executeRequestBinaryAsync(ptr, len, cap, completionToken) != 0;
}

@pragma('vm:prefer-inline')
bool executeRequestsBatchBinaryAsync(Pointer<Uint8> ptr, int len, int cap, int completionToken) {
  _FFICache._ensureInitialized();
  return _FFICache._executeRequestsBatchBinaryAsync(ptr, len, cap, completionToken) != 0;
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
void freeBufferWithCapacity(Pointer<Uint8> ptr, int len, int cap) {
  _FFICache._ensureInitialized();
  _FFICache._freeBufferWithCapacity(ptr, len, cap);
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