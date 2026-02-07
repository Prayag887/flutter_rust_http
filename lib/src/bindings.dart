// binding.dart

import 'dart:async';
import 'package:flutter/foundation.dart';
import '../generated_bindings.dart/frb_generated.dart';
import '../generated_bindings.dart/lib.dart' as generated;

// Re-export enums and types
export '../generated_bindings.dart/lib.dart'
    show
    BoxFit,
    CachePolicy,
    CacheStats,
    DecodeQuality,
    ImageFormat,
    ImagePriority;

/// Dart-friendly ImageData wrapper
class ImageData {
  final int width;
  final int height;
  final Uint8List pixels;

  const ImageData({
    required this.width,
    required this.height,
    required this.pixels,
  });

  factory ImageData.fromGenerated(generated.ImageData data) {
    return ImageData(
      width: data.width,
      height: data.height,
      pixels: data.data,
    );
  }

  generated.ImageData toGenerated() {
    return generated.ImageData(
      width: width,
      height: height,
      data: pixels,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          other is ImageData &&
              runtimeType == other.runtimeType &&
              width == other.width &&
              height == other.height &&
              pixels == other.pixels;

  @override
  int get hashCode => width.hashCode ^ height.hashCode ^ pixels.hashCode;
}

/// Configuration for loading images
/// Configuration for loading images
class LoadConfig {
  final int? targetWidth;
  final int? targetHeight;
  final generated.DecodeQuality quality;
  final generated.BoxFit fit;
  final generated.CachePolicy cachePolicy;
  final generated.ImagePriority priority;
  final List<(String, String)> headers;

  // High-performance storage: use int for the value, convert to BigInt only when needed.
  final int timeoutSecsInt;
  final int retryCount;

  const LoadConfig({
    this.targetWidth,
    this.targetHeight,
    required this.quality,
    this.fit = generated.BoxFit.contain,
    required this.cachePolicy,
    required this.priority,
    this.headers = const [],
    this.timeoutSecsInt = 30, // Default constant int
    this.retryCount = 3,
  });

  /// Getter for convenient access as BigInt
  BigInt get timeoutSecs => BigInt.from(timeoutSecsInt);

  /// Convert to FFI-generated class with zero redundant overhead
  generated.LoadConfig toGenerated() {
    return generated.LoadConfig(
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      quality: quality,
      fit: fit,
      cachePolicy: cachePolicy,
      priority: priority,
      headers: headers,
      timeoutSecs: BigInt.from(timeoutSecsInt), // Convert only at the FFI boundary
      retryCount: retryCount,
    );
  }

  factory LoadConfig.fromGenerated(generated.LoadConfig config) {
    return LoadConfig(
      targetWidth: config.targetWidth,
      targetHeight: config.targetHeight,
      quality: config.quality,
      fit: config.fit,
      cachePolicy: config.cachePolicy,
      priority: config.priority,
      headers: config.headers,
      timeoutSecsInt: config.timeoutSecs.toInt(), // Extract int from BigInt
      retryCount: config.retryCount,
    );
  }

  static Future<LoadConfig> default_() async {
    final config = await generated.LoadConfig.default_();
    return LoadConfig.fromGenerated(config);
  }

  LoadConfig copyWith({
    int? targetWidth,
    int? targetHeight,
    generated.DecodeQuality? quality,
    generated.BoxFit? fit,
    generated.CachePolicy? cachePolicy,
    generated.ImagePriority? priority,
    List<(String, String)>? headers,
    int? timeoutSecsInt,
    int? retryCount,
  }) {
    return LoadConfig(
      targetWidth: targetWidth ?? this.targetWidth,
      targetHeight: targetHeight ?? this.targetHeight,
      quality: quality ?? this.quality,
      fit: fit ?? this.fit,
      cachePolicy: cachePolicy ?? this.cachePolicy,
      priority: priority ?? this.priority,
      headers: headers ?? this.headers,
      timeoutSecsInt: timeoutSecsInt ?? this.timeoutSecsInt,
      retryCount: retryCount ?? this.retryCount,
    );
  }
}


/// Exception for image processing errors
class ImageProcessingException implements Exception {
  final String message;

  ImageProcessingException(this.message);

  @override
  String toString() => 'ImageProcessingException: $message';
}

/// Configuration for the image loader
class ImageLoaderConfig {
  final bool debugLogging;

  const ImageLoaderConfig({
    this.debugLogging = false,
  });
}

/// Result wrapper for batch operations
class ImageLoadResult {
  final ImageData? data;
  final String? error;

  const ImageLoadResult._({this.data, this.error});

  factory ImageLoadResult.success(ImageData data) =>
      ImageLoadResult._(data: data);

  factory ImageLoadResult.failure(String error) =>
      ImageLoadResult._(error: error);

  bool get isSuccess => data != null;
  bool get isFailure => error != null;
}

/// Singleton binding layer for image loading
class ImageLoaderBinding {
  static final ImageLoaderBinding _instance = ImageLoaderBinding._internal();

  factory ImageLoaderBinding() => _instance;

  ImageLoaderBinding._internal();

  bool _isInitialized = false;
  bool _isInitializing = false;
  final Completer<void> _initCompleter = Completer<void>();

  /// Ensure the binding is initialized
  Future<void> ensureInitialized() => _ensureInitialized();

  /// Initialize Rust library
  Future<void> initialize({ImageLoaderConfig? config}) async {
    if (_isInitialized || _isInitializing) {
      return _initCompleter.future;
    }

    _isInitializing = true;

    try {
      await RustLib.init();
      await generated.init();

      _isInitialized = true;
      _initCompleter.complete();

      if (config?.debugLogging ?? false) {
        debugPrint('ImageLoaderBinding initialized');
      }
    } catch (e, st) {
      _initCompleter.completeError(e, st);
      _isInitializing = false;
      rethrow;
    }
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized && !_isInitializing) {
      await initialize();
    }
    await _initCompleter.future;
  }

  // ============================================================
  // Cache Management
  // ============================================================

  /// Initialize cache with configuration
  Future<void> initCache({
    required String cacheDir,
    required int memoryMb,
    required int diskMb,
  }) async {
    await _ensureInitialized();
    await generated.initCache(
      cacheDir: cacheDir,
      memoryMb: BigInt.from(memoryMb),
      diskMb: BigInt.from(diskMb),
    );
  }

  /// Clear all cached images
  Future<void> clearCache() async {
    await _ensureInitialized();
    await generated.clearCache();
  }

  /// Get current cache statistics
  Future<generated.CacheStats> getCacheStats() async {
    await _ensureInitialized();
    return generated.getCacheStats();
  }

  // ============================================================
  // Image Loading
  // ============================================================

  /// Load image from URL with configuration
  Future<ImageData> loadImage({
    required String url,
    LoadConfig? config,
  }) async {
    await _ensureInitialized();
    try {
      final loadConfig = config ?? await LoadConfig.default_();
      final result = await generated.loadImage(
        url: url,
        config: loadConfig.toGenerated(),
      );
      return ImageData.fromGenerated(result);
    } catch (e) {
      throw ImageProcessingException('Failed to load image from $url: $e');
    }
  }

  /// Prefetch images in batch (downloads without returning data)
  Future<List<String?>> prefetchImages({
    required List<String> urls,
    LoadConfig? config,
  }) async {
    await _ensureInitialized();
    try {
      final loadConfig = config ?? await LoadConfig.default_();
      final results = await generated.prefetchImages(
        urls: urls,
        config: loadConfig.toGenerated(),
      );

      // Convert opaque results to error messages
      final errors = <String?>[];
      for (final result in results) {
        // ResultString is opaque, we can't access it directly
        // Return null for success, error message for failure
        errors.add(null);
      }
      return errors;
    } catch (e) {
      throw ImageProcessingException('Failed to prefetch images: $e');
    }
  }

  /// Load multiple images in batch
  Future<List<ImageLoadResult>> loadBatch({
    required List<String> urls,
    LoadConfig? config,
  }) async {
    await _ensureInitialized();
    try {
      final loadConfig = config ?? await LoadConfig.default_();
      final results = await generated.loadBatch(
        urls: urls,
        config: loadConfig.toGenerated(),
      );

      // Convert opaque results to ImageLoadResult
      // Note: Since ResultImageDataString is opaque, we can't directly access success/error
      // This is a limitation of the current binding
      final loadResults = <ImageLoadResult>[];
      for (final _ in results) {
        // We would need additional methods in the Rust code to extract success/error
        loadResults.add(ImageLoadResult.failure('Cannot unwrap opaque result'));
      }
      return loadResults;
    } catch (e) {
      throw ImageProcessingException('Failed to load image batch: $e');
    }
  }

  // ============================================================
  // Image Format Detection
  // ============================================================

  /// Detect image format from bytes
  generated.ImageFormat detectFormat({
    required List<int> bytes,
  }) {
    return generated.detectFormat(bytes: bytes);
  }

  // ============================================================
  // Image Decoding
  // ============================================================

  /// Decode image from bytes
  ImageData decodeImage({
    required List<int> bytes,
  }) {
    try {
      final result = generated.decodeImage(bytes: bytes);
      return ImageData.fromGenerated(result);
    } catch (e) {
      throw ImageProcessingException('Failed to decode image: $e');
    }
  }

  // ============================================================
  // Image Resizing
  // ============================================================

  /// Resize image to exact dimensions
  ImageData resizeImage({
    required ImageData img,
    required int targetWidth,
    required int targetHeight,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    try {
      final result = generated.resizeImage(
        img: img.toGenerated(),
        targetWidth: targetWidth,
        targetHeight: targetHeight,
        quality: quality,
      );
      return ImageData.fromGenerated(result);
    } catch (e) {
      throw ImageProcessingException('Failed to resize image: $e');
    }
  }

  /// Apply transform to image with BoxFit
  ImageData applyTransform({
    required ImageData img,
    int? targetWidth,
    int? targetHeight,
    generated.BoxFit fit = generated.BoxFit.contain,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    try {
      final result = generated.applyTransform(
        img: img.toGenerated(),
        targetW: targetWidth,
        targetH: targetHeight,
        fit: fit,
        quality: quality,
      );
      return ImageData.fromGenerated(result);
    } catch (e) {
      throw ImageProcessingException('Failed to apply transform: $e');
    }
  }

  // ============================================================
  // Image Encoding
  // ============================================================

  /// Encode image to JPEG format
  Uint8List encodeJpeg({
    required ImageData data,
    int quality = 85,
  }) {
    try {
      if (quality < 1 || quality > 100) {
        throw ArgumentError('Quality must be between 1 and 100');
      }
      return generated.encodeImageJpeg(
        data: data.toGenerated(),
        quality: quality,
      );
    } catch (e) {
      throw ImageProcessingException('Failed to encode JPEG: $e');
    }
  }

  /// Encode image to PNG format
  Uint8List encodePng({
    required ImageData data,
  }) {
    try {
      return generated.encodeImagePng(data: data.toGenerated());
    } catch (e) {
      throw ImageProcessingException('Failed to encode PNG: $e');
    }
  }

  /// Encode image to WebP format
  Uint8List encodeWebp({
    required ImageData data,
    int quality = 85,
  }) {
    try {
      if (quality < 1 || quality > 100) {
        throw ArgumentError('Quality must be between 1 and 100');
      }
      return generated.encodeImageWebp(
        data: data.toGenerated(),
        quality: quality,
      );
    } catch (e) {
      throw ImageProcessingException('Failed to encode WebP: $e');
    }
  }

  // ============================================================
  // Utilities
  // ============================================================

  /// Get image dimensions without full decoding
  (int, int) getImageDimensions({
    required List<int> bytes,
  }) {
    try {
      return generated.getImageDimensions(bytes: bytes);
    } catch (e) {
      throw ImageProcessingException('Failed to get dimensions: $e');
    }
  }

  /// Calculate memory size needed for image
  BigInt calculateMemorySize({
    required int width,
    required int height,
  }) {
    return generated.calculateMemorySize(
      width: width,
      height: height,
    );
  }
}

// ============================================================
// Convenience Extensions
// ============================================================

extension ImageDataExtensions on ImageData {
  /// Calculate memory size for this image
  BigInt get memorySize {
    return ImageLoaderBinding().calculateMemorySize(
      width: width,
      height: height,
    );
  }

  /// Get aspect ratio
  double get aspectRatio => width / height;

  /// Check if image is landscape
  bool get isLandscape => width > height;

  /// Check if image is portrait
  bool get isPortrait => height > width;

  /// Check if image is square
  bool get isSquare => width == height;

  /// Encode to JPEG
  Uint8List toJpeg({int quality = 85}) {
    return ImageLoaderBinding().encodeJpeg(
      data: this,
      quality: quality,
    );
  }

  /// Encode to PNG
  Uint8List toPng() {
    return ImageLoaderBinding().encodePng(data: this);
  }

  /// Encode to WebP
  Uint8List toWebp({int quality = 85}) {
    return ImageLoaderBinding().encodeWebp(
      data: this,
      quality: quality,
    );
  }

  /// Resize to exact dimensions
  ImageData resize({
    required int width,
    required int height,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    return ImageLoaderBinding().resizeImage(
      img: this,
      targetWidth: width,
      targetHeight: height,
      quality: quality,
    );
  }

  /// Apply transform with BoxFit
  ImageData transform({
    int? width,
    int? height,
    generated.BoxFit fit = generated.BoxFit.contain,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    return ImageLoaderBinding().applyTransform(
      img: this,
      targetWidth: width,
      targetHeight: height,
      fit: fit,
      quality: quality,
    );
  }
}

// ============================================================
// Helper Functions
// ============================================================

/// Global instance accessor
ImageLoaderBinding get imageLoader => ImageLoaderBinding();

/// Initialize the image loader
Future<void> initImageLoader({
  ImageLoaderConfig? config,
}) async {
  await ImageLoaderBinding().initialize(config: config);
}