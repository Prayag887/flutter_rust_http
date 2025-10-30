import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'dart:ffi';

import 'bindings.dart';

class FlutterRustHttp {
  static final FlutterRustHttp instance = FlutterRustHttp._private();
  FlutterRustHttp._private();

  bool _initialized = false;
  Completer<void>? _initCompleter;
  int _nextToken = 0;
  final Map<int, Completer<dynamic>> _completers = {};

  Timer? _pollTimer;
  late final Pointer<NativeFunction<CompletionCallback>> _callbackPointer;

  // Static reference for the completion callback
  static FlutterRustHttp get _callbackInstance => instance;

  /// Initialize - sets up the Rust client and starts polling for completions
  Future<void> init() async {
    if (_initialized) return;
    if (_initCompleter != null) {
      await _initCompleter!.future;
      return;
    }

    _initCompleter = Completer<void>();

    try {
      // Initialize Rust HTTP client
      final ok = initHttpClient();
      if (!ok) {
        throw Exception('initHttpClient() failed');
      }

      // Create callback pointer for polling
      _callbackPointer = Pointer.fromFunction<CompletionCallback>(_staticCompletionCallback);

      // Start polling timer (every 16ms = ~60 FPS)
      _startPolling();

      _initialized = true;
      _initCompleter!.complete();
      _initCompleter = null;
      print('Rust HTTP client initialized with polling.');
    } catch (e) {
      _initCompleter!.completeError(e);
      _initCompleter = null;
      rethrow;
    }
  }

  /// Start polling timer for async completions
  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      _pollCompletions();
    });
  }

  /// Poll for completed async operations
  void _pollCompletions() {
    // Skip polling if no pending requests
    if (_completers.isEmpty) return;

    // Optional: Check if there are any completions before polling
    if (!hasPendingCompletions()) return;

    // Poll up to 100 completions per tick
    try {
      final processed = pollCompletions(_callbackPointer, 100);
      // Optional: log if needed for debugging
      // if (processed > 0) print('Processed $processed completions');
    } catch (e) {
      print('Error polling completions: $e');
    }
  }

  /// Static completion callback handler - called from Rust via polling
  static void _staticCompletionCallback(int token, Pointer<Uint8> ptr, int len) {
    _callbackInstance._handleCompletion(token, ptr, len);
  }

  /// Instance method to handle completion - called from static callback
  void _handleCompletion(int token, Pointer<Uint8> ptr, int len) {
    final completer = _completers.remove(token);
    if (completer == null) {
      print('Warning: No completer found for token $token');
      // Still need to free the buffer even if no completer
      if (ptr != nullptr && len > 0) {
        freeBuffer(ptr, len);
      }
      return;
    }

    try {
      if (ptr == nullptr || len == 0) {
        completer.completeError(Exception('Request failed in Rust'));
        return;
      }

      // Copy the result data
      final resultBytes = ptr.asTypedList(len).toList();

      // Free the Rust buffer immediately after copying
      freeBuffer(ptr, len);

      // Parse JSON result
      final resultJson = utf8.decode(resultBytes);
      final result = jsonDecode(resultJson);
      completer.complete(result);
    } catch (e) {
      // Make sure to free buffer even on error
      if (ptr != nullptr && len > 0) {
        try {
          freeBuffer(ptr, len);
        } catch (_) {}
      }
      completer.completeError(e);
    }
  }

  /// Ultra-fast single request using Rust's async worker (zero-copy)
  @pragma('vm:prefer-inline')
  Future<Map<String, dynamic>> request(Map<String, dynamic> payload) async {
    await init();

    // Convert to JSON bytes
    final jsonStr = jsonEncode(payload);
    final jsonBytes = utf8.encode(jsonStr);

    // Use zero-copy owned buffer
    final buffer = allocateRequestBuffer(jsonBytes.length);
    if (buffer.ptr == nullptr) {
      throw Exception('Failed to allocate buffer');
    }

    try {
      // Copy data into Rust-allocated buffer
      final nativeList = buffer.ptr.asTypedList(buffer.cap);
      nativeList.setRange(0, jsonBytes.length, jsonBytes);

      // Set the actual length
      setBufferLen(buffer.ptr, jsonBytes.length, buffer.cap);

      // Generate unique token for this async operation
      final token = _nextToken++;
      final completer = Completer<Map<String, dynamic>>();
      _completers[token] = completer;

      // Execute async - returns immediately, result comes via callback
      final success = executeRequestBinaryAsync(
        buffer.ptr,
        jsonBytes.length,
        buffer.cap,
        token,
      );

      if (!success) {
        _completers.remove(token);
        throw Exception('Failed to send async request to Rust');
      }

      // Buffer ownership transferred to Rust, don't free it here
      // Rust will free it after processing
      return await completer.future;
    } catch (e) {
      // Only free buffer if we failed before transferring ownership
      freeBufferWithCapacity(buffer.ptr, 0, buffer.cap);
      rethrow;
    }
  }

  /// Ultra-fast batch request using Rust's async worker (zero-copy)
  @pragma('vm:prefer-inline')
  Future<List<Map<String, dynamic>>> requestBatch(List<Map<String, dynamic>> payloads) async {
    await init();

    final jsonStr = jsonEncode(payloads);
    final jsonBytes = utf8.encode(jsonStr);

    final buffer = allocateRequestBuffer(jsonBytes.length);
    if (buffer.ptr == nullptr) {
      throw Exception('Failed to allocate buffer');
    }

    try {
      final nativeList = buffer.ptr.asTypedList(buffer.cap);
      nativeList.setRange(0, jsonBytes.length, jsonBytes);

      // Set the actual length
      setBufferLen(buffer.ptr, jsonBytes.length, buffer.cap);

      final token = _nextToken++;
      final completer = Completer<List<Map<String, dynamic>>>();
      _completers[token] = completer;

      final success = executeRequestsBatchBinaryAsync(
        buffer.ptr,
        jsonBytes.length,
        buffer.cap,
        token,
      );

      if (!success) {
        _completers.remove(token);
        throw Exception('Failed to send async batch request to Rust');
      }

      return await completer.future;
    } catch (e) {
      freeBufferWithCapacity(buffer.ptr, 0, buffer.cap);
      rethrow;
    }
  }

  /// Synchronous fallback for compatibility (uses Future but blocks in Rust)
  @pragma('vm:prefer-inline')
  Future<Map<String, dynamic>> requestSync(Map<String, dynamic> payload) async {
    await init();

    final jsonStr = jsonEncode(payload);
    final jsonBytes = utf8.encode(jsonStr);

    // Allocate temporary buffer for synchronous call
    final ptr = malloc<Uint8>(jsonBytes.length);
    try {
      ptr.asTypedList(jsonBytes.length).setAll(0, jsonBytes);
      final buffer = executeRequestBinary(ptr, jsonBytes.length);

      if (buffer.ptr == nullptr) {
        throw Exception('Null response from Rust');
      }

      try {
        final resultBytes = buffer.ptr.asTypedList(buffer.len);
        final resultJson = utf8.decode(resultBytes);
        return jsonDecode(resultJson) as Map<String, dynamic>;
      } finally {
        freeBuffer(buffer.ptr, buffer.len);
      }
    } finally {
      malloc.free(ptr);
    }
  }

  /// Synchronous batch fallback for compatibility
  @pragma('vm:prefer-inline')
  Future<List<Map<String, dynamic>>> requestBatchSync(List<Map<String, dynamic>> payloads) async {
    await init();

    final jsonStr = jsonEncode(payloads);
    final jsonBytes = utf8.encode(jsonStr);

    final ptr = malloc<Uint8>(jsonBytes.length);
    try {
      ptr.asTypedList(jsonBytes.length).setAll(0, jsonBytes);
      final buffer = executeRequestsBatchBinary(ptr, jsonBytes.length);

      if (buffer.ptr == nullptr) {
        throw Exception('Null response from Rust');
      }

      try {
        final resultBytes = buffer.ptr.asTypedList(buffer.len);
        final resultJson = utf8.decode(resultBytes);
        return (jsonDecode(resultJson) as List).cast<Map<String, dynamic>>();
      } finally {
        freeBuffer(buffer.ptr, buffer.len);
      }
    } finally {
      malloc.free(ptr);
    }
  }

  // HTTP helper methods - all async now
  @pragma('vm:prefer-inline')
  Future<Map<String, dynamic>> get(String url, {Map<String, dynamic>? headers}) {
    return request(_createCompleteRequest(url, 'GET', headers));
  }

  @pragma('vm:prefer-inline')
  Future<Map<String, dynamic>> post(String url, {Map<String, dynamic>? headers, dynamic body}) {
    final req = _createCompleteRequest(url, 'POST', headers);
    if (body != null) req['body'] = body;
    return request(req);
  }

  @pragma('vm:prefer-inline')
  Future<Map<String, dynamic>> put(String url, {Map<String, dynamic>? headers, dynamic body}) {
    final req = _createCompleteRequest(url, 'PUT', headers);
    if (body != null) req['body'] = body;
    return request(req);
  }

  @pragma('vm:prefer-inline')
  Future<Map<String, dynamic>> patch(String url, {Map<String, dynamic>? headers, dynamic body}) {
    final req = _createCompleteRequest(url, 'PATCH', headers);
    if (body != null) req['body'] = body;
    return request(req);
  }

  @pragma('vm:prefer-inline')
  Future<Map<String, dynamic>> delete(String url, {Map<String, dynamic>? headers}) {
    return request(_createCompleteRequest(url, 'DELETE', headers));
  }

  @pragma('vm:prefer-inline')
  Map<String, dynamic> _createCompleteRequest(String url, String method, Map<String, dynamic>? headers) {
    return <String, dynamic>{
      'url': url,
      'method': method,
      'headers': headers ?? <String, String>{},
      'body': null,
      'query_params': <String, String>{},
      'timeout_ms': 30000,
      'follow_redirects': true,
      'max_redirects': 5,
      'connect_timeout_ms': 15000,
      'read_timeout_ms': 30000,
      'write_timeout_ms': 30000,
      'auto_referer': true,
      'decompress': true,
      'http3_only': false,
    };
  }

  /// Clean up resources
  Future<void> shutdown() async {
    // Stop polling
    _pollTimer?.cancel();
    _pollTimer = null;

    // Complete all pending requests with error
    _completers.forEach((token, completer) {
      if (!completer.isCompleted) {
        completer.completeError(Exception('Client shutdown'));
      }
    });
    _completers.clear();

    shutdownHttpClient();
    _initialized = false;
  }

  // Get pending request count for debugging
  int get pendingRequests => _completers.length;

  // Get pending completions count from Rust
  int get pendingCompletions => pendingCompletionsCount();
}

// FFI function signature for the completion callback
typedef CompletionCallback = Void Function(
    Uint64 token,
    Pointer<Uint8> ptr,
    Uint64 len,
    );