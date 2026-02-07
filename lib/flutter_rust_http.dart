library flutter_rust_http;

import 'dart:typed_data';

import 'generated_bindings.dart/lib.dart';

export './src/bindings.dart' show
ImageData,
ImageFormat,
DecodeQuality,
ImageProcessingException,
ImageLoaderConfig;

export './src/client.dart' show ImageLoaderClient;

/// Note: We no longer need to re-export GeneratedImageData separately
/// since ImageData is already exported from bindings.dart

/// Extension methods for ImageData
extension ImageDataExtensions on ImageData {
  /// Get the aspect ratio
  double get aspectRatio => width / height;

  /// Get the pixel count
  int get pixelCount => width * height;

  /// Check if the image is portrait
  bool get isPortrait => height > width;

  /// Check if the image is landscape
  bool get isLandscape => width > height;

  /// Check if the image is square
  bool get isSquare => width == height;

  /// Create a copy with new dimensions
  ImageData copyWith({
    int? width,
    int? height,
    Uint8List? pixels,
  }) {
    return ImageData(
      width: width ?? this.width,
      height: height ?? this.height,
      data: pixels ?? data,
    );
  }
}

/// Extension methods for image format detection
extension ImageFormatExtensions on ImageFormat {
  /// Get the file extension
  String get extension {
    switch (this) {
      case ImageFormat.jpeg:
        return 'jpg';
      case ImageFormat.png:
        return 'png';
      case ImageFormat.webp:
        return 'webp';
      case ImageFormat.gif:
        return 'gif';
      case ImageFormat.unknown:
        return '';
    }
  }

  /// Get the MIME type
  String get mimeType {
    switch (this) {
      case ImageFormat.jpeg:
        return 'image/jpeg';
      case ImageFormat.png:
        return 'image/png';
      case ImageFormat.webp:
        return 'image/webp';
      case ImageFormat.gif:
        return 'image/gif';
      case ImageFormat.unknown:
        return 'application/octet-stream';
    }
  }

  /// Check if format is supported for encoding
  bool get isEncodable {
    return this == ImageFormat.jpeg ||
        this == ImageFormat.png ||
        this == ImageFormat.webp;
  }
}