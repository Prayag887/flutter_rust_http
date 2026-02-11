// import 'dart:ui' as ui;
// import 'package:flutter/foundation.dart';
// import 'package:flutter/widgets.dart';
//
// import '../flutter_rust_http.dart';
//
// /// Flutter ImageProvider backed by Rust image loader
// ///
// /// Usage:
// /// Image(image: RustImageProvider(url))
// class RustImageProvider extends ImageProvider<RustImageProvider> {
//   final String url;
//
//   const RustImageProvider(this.url);
//
//   @override
//   Future<RustImageProvider> obtainKey(ImageConfiguration configuration) {
//     return SynchronousFuture<RustImageProvider>(this);
//   }
//
//   @override
//   ImageStreamCompleter loadImage(
//       RustImageProvider key,
//       ImageDecoderCallback decode, // required by framework, but unused
//       ) {
//     return OneFrameImageStreamCompleter(_loadAsync(key));
//   }
//
//   Future<ImageInfo> _loadAsync(RustImageProvider key) async {
//     // 1️⃣ Load from Rust (already decoded RGBA)
//     final ui.Image image =
//     await ImageLoaderClient.loadUiImageFromUrl(url: key.url);
//
//     // 2️⃣ Return ImageInfo (scale = 1.0 like Image.network)
//     return ImageInfo(
//       image: image,
//       scale: 1.0,
//     );
//   }
//
//   @override
//   bool operator ==(Object other) =>
//       identical(this, other) ||
//           other is RustImageProvider && other.url == url;
//
//   @override
//   int get hashCode => url.hashCode;
// }