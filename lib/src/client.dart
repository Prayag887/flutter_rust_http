// client.dart
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_rust_http/generated_bindings.dart/lib.dart' as generated;

import 'bindings.dart';

/// High-level client for image loading and processing
/// Provides a simplified API over the ImageLoaderBinding
class ImageLoaderClient {
  static final ImageLoaderBinding _binding = ImageLoaderBinding();

  /// Initialize the image loader with optional configuration
  static Future<bool> initialize({ImageLoaderConfig? config}) async {
    try {
      await _binding.initialize(config: config);
      return true;
    } catch (e, st) {
      print('Failed to initialize ImageLoader: $e\n$st');
      return false;
    }
  }

  // ============================================================
  // Cache Management
  // ============================================================

  /// Initialize cache with configuration
  static Future<void> initCache({
    required String cacheDir,
    required int memoryMb,
    required int diskMb,
  }) async {
    await _binding.initCache(
      cacheDir: cacheDir,
      memoryMb: memoryMb,
      diskMb: diskMb,
    );
  }

  /// Clear all cached images
  static Future<void> clearCache() async {
    await _binding.clearCache();
  }

  /// Get current cache statistics
  static Future<generated.CacheStats> getCacheStats() async {
    return await _binding.getCacheStats();
  }

  // ============================================================
  // Image Loading from URL
  // ============================================================

  static Future<ui.Image> toUiImage(ImageData image) async {
    final completer = Completer<ui.Image>();
    // Make sure pixels are Uint8List
    final bytes =image.pixels;

    ui.decodeImageFromPixels(
      bytes,
      image.width,
      image.height,
      ui.PixelFormat.rgba8888,
          (img) => completer.complete(img),
    );

    return completer.future;
  }

  static Future<ui.Image> loadUiImageFromUrl({
    required String url,
    int? targetWidth,
    int? targetHeight,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
    generated.BoxFit fit = generated.BoxFit.contain,
  }) async {
    final image = await loadFromUrl(
      url: url,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      quality: quality,
      fit: fit,
    );
    return await toUiImage(image);
  }

  /// Load image from URL with optional configuration
  static Future<ImageData> loadFromUrl({
    required String url,
    int? targetWidth,
    int? targetHeight,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
    generated.BoxFit fit = generated.BoxFit.contain,
    generated.CachePolicy cachePolicy = generated.CachePolicy.memoryFirst,
    generated.ImagePriority priority = generated.ImagePriority.normal,
    List<(String, String)> headers = const [],
    int timeoutSecs = 30,
    int retryCount = 3,
  }) async {
    final config = LoadConfig(
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      quality: quality,
      fit: fit,
      cachePolicy: cachePolicy,
      priority: priority,
      headers: headers,
      timeoutSecsInt: timeoutSecs,
      retryCount: retryCount,
    );

    return await _binding.loadImage(url: url, config: config);
  }

  /// Load thumbnail from URL with automatic sizing
  static Future<ImageData> loadThumbnail({
    required String url,
    int maxDimension = 256,
    generated.DecodeQuality quality = generated.DecodeQuality.fast,
  }) async {
    return await loadFromUrl(
      url: url,
      targetWidth: maxDimension,
      targetHeight: maxDimension,
      quality: quality,
      fit: generated.BoxFit.cover,
    );
  }

  /// Prefetch image (download and cache without returning data)
  static Future<void> prefetch({
    required String url,
    LoadConfig? config,
  }) async {
    final urls = [url];
    await _binding.prefetchImages(urls: urls, config: config);
  }

  /// Prefetch multiple images in batch
  static Future<List<String?>> prefetchBatch({
    required List<String> urls,
    LoadConfig? config,
  }) async {
    return await _binding.prefetchImages(urls: urls, config: config);
  }

  /// Load multiple images in batch
  static Future<List<ImageLoadResult>> loadBatch({
    required List<String> urls,
    LoadConfig? config,
  }) async {
    return await _binding.loadBatch(urls: urls, config: config);
  }

  // ============================================================
  // Image Loading from Bytes
  // ============================================================

  /// Load image from bytes with automatic format detection
  static ImageData loadFromBytes({
    required Uint8List bytes,
  }) {
    return _binding.decodeImage(bytes: bytes);
  }

  /// Load image from bytes with specific format
  static ImageData decode({
    required Uint8List bytes,
  }) {
    return _binding.decodeImage(bytes: bytes);
  }

  /// Create thumbnail from bytes
  static ImageData createThumbnail({
    required Uint8List bytes,
    int maxDimension = 256,
    generated.DecodeQuality quality = generated.DecodeQuality.fast,
  }) {
    final image = loadFromBytes(bytes: bytes);
    return image.transform(
      width: maxDimension,
      height: maxDimension,
      fit: generated.BoxFit.cover,
      quality: quality,
    );
  }

  // ============================================================
  // Format Detection
  // ============================================================

  /// Detect image format from bytes
  static generated.ImageFormat detectFormat(Uint8List bytes) {
    return _binding.detectFormat(bytes: bytes);
  }

  /// Check if bytes represent a valid image
  static bool isValidImage(Uint8List bytes) {
    final format = detectFormat(bytes);
    return format != generated.ImageFormat.unknown;
  }

  // ============================================================
  // Image Processing
  // ============================================================

  /// Resize image to exact dimensions
  static ImageData resize({
    required ImageData image,
    required int width,
    required int height,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    return _binding.resizeImage(
      img: image,
      targetWidth: width,
      targetHeight: height,
      quality: quality,
    );
  }

  /// Apply transform with BoxFit
  static ImageData transform({
    required ImageData image,
    int? width,
    int? height,
    generated.BoxFit fit = generated.BoxFit.contain,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    return _binding.applyTransform(
      img: image,
      targetWidth: width,
      targetHeight: height,
      fit: fit,
      quality: quality,
    );
  }

  /// Resize to fit within maximum dimensions while preserving aspect ratio
  static ImageData fitWithin({
    required ImageData image,
    required int maxWidth,
    required int maxHeight,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    return transform(
      image: image,
      width: maxWidth,
      height: maxHeight,
      fit: generated.BoxFit.contain,
      quality: quality,
    );
  }

  /// Resize to cover dimensions (may crop)
  static ImageData cover({
    required ImageData image,
    required int width,
    required int height,
    generated.DecodeQuality quality = generated.DecodeQuality.balanced,
  }) {
    return transform(
      image: image,
      width: width,
      height: height,
      fit: generated.BoxFit.cover,
      quality: quality,
    );
  }

  // ============================================================
  // Encoding
  // ============================================================

  /// Encode image to JPEG format
  static Uint8List encodeJpeg({
    required ImageData image,
    int quality = 85,
  }) {
    return _binding.encodeJpeg(data: image, quality: quality);
  }

  /// Encode image to PNG format
  static Uint8List encodePng({
    required ImageData image,
  }) {
    return _binding.encodePng(data: image);
  }

  /// Encode image to WebP format
  static Uint8List encodeWebp({
    required ImageData image,
    int quality = 85,
  }) {
    return _binding.encodeWebp(data: image, quality: quality);
  }

  // ============================================================
  // Utilities
  // ============================================================

  /// Get image dimensions without full decoding
  static (int width, int height) getDimensions(Uint8List bytes) {
    return _binding.getImageDimensions(bytes: bytes);
  }

  /// Calculate memory size needed for image
  static int calculateMemorySize({
    required int width,
    required int height,
  }) {
    final size = _binding.calculateMemorySize(width: width, height: height);
    return size.toInt();
  }

  /// Format memory size in human-readable format
  static String formatMemorySize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  // ============================================================
  // Convenience Workflows
  // ============================================================

  /// Complete workflow: Load from URL, resize, and encode
  static Future<Uint8List> processFromUrl({
    required String url,
    required int targetWidth,
    required int targetHeight,
    generated.BoxFit fit = generated.BoxFit.contain,
    String format = 'jpeg',
    int quality = 85,
  }) async {
    final image = await loadFromUrl(
      url: url,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      fit: fit,
    );

    switch (format.toLowerCase()) {
      case 'jpeg':
      case 'jpg':
        return encodeJpeg(image: image, quality: quality);
      case 'png':
        return encodePng(image: image);
      case 'webp':
        return encodeWebp(image: image, quality: quality);
      default:
        throw ArgumentError('Unsupported format: $format');
    }
  }

  /// Complete workflow: Load from bytes, resize, and encode
  static Uint8List processFromBytes({
    required Uint8List bytes,
    int? targetWidth,
    int? targetHeight,
    generated.BoxFit fit = generated.BoxFit.contain,
    String format = 'jpeg',
    int quality = 85,
  }) {
    var image = loadFromBytes(bytes: bytes);

    if (targetWidth != null || targetHeight != null) {
      image = transform(
        image: image,
        width: targetWidth,
        height: targetHeight,
        fit: fit,
      );
    }

    switch (format.toLowerCase()) {
      case 'jpeg':
      case 'jpg':
        return encodeJpeg(image: image, quality: quality);
      case 'png':
        return encodePng(image: image);
      case 'webp':
        return encodeWebp(image: image, quality: quality);
      default:
        throw ArgumentError('Unsupported format: $format');
    }
  }

  /// Optimize image (decode, resize to reasonable size, re-encode)
  static Uint8List optimize({
    required Uint8List bytes,
    int maxDimension = 1920,
    String outputFormat = 'jpeg',
    int quality = 85,
  }) {
    final image = loadFromBytes(bytes: bytes);

    // Only resize if larger than max
    ImageData optimized = image;
    if (image.width > maxDimension || image.height > maxDimension) {
      optimized = fitWithin(
        image: image,
        maxWidth: maxDimension,
        maxHeight: maxDimension,
      );
    }

    switch (outputFormat.toLowerCase()) {
      case 'jpeg':
      case 'jpg':
        return encodeJpeg(image: optimized, quality: quality);
      case 'png':
        return encodePng(image: optimized);
      case 'webp':
        return encodeWebp(image: optimized, quality: quality);
      default:
        throw ArgumentError('Unsupported format: $outputFormat');
    }
  }
}