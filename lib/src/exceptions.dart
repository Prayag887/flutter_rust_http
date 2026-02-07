// exceptions.dart
class ImageCacheException implements Exception {
  final String message;
  final String? url;

  ImageCacheException(this.message, {this.url});

  @override
  String toString() {
    return 'ImageCacheException: $message${url != null ? ' (URL: $url)' : ''}';
  }
}

class NetworkException implements Exception {
  final String message;
  final int? statusCode;

  NetworkException(this.message, {this.statusCode});

  @override
  String toString() {
    return 'NetworkException: $message${statusCode != null ? ' (Status: $statusCode)' : ''}';
  }
}

class CacheException implements Exception {
  final String message;

  CacheException(this.message);

  @override
  String toString() => 'CacheException: $message';
}