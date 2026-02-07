import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_rust_http/flutter_rust_http.dart';

void main() {
  runApp(const MaterialApp(home: NewsFeedComparison()));
}

class NewsFeedComparison extends StatelessWidget {
  const NewsFeedComparison({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Image Loader Comparison'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Custom Plugin'),
              Tab(text: 'Image.network'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            CustomPluginTab(),
            ImageNetworkTab(),
          ],
        ),
      ),
    );
  }
}

// ========== TAB 1: Custom Plugin ==========
class CustomPluginTab extends StatefulWidget {
  const CustomPluginTab({super.key});

  @override
  State<CustomPluginTab> createState() => _CustomPluginTabState();
}

class _CustomPluginTabState extends State<CustomPluginTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _controller = ScrollController();
  final List<String> _urls = [];
  bool _loadingMore = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _generateUrls(50);
    _controller.addListener(_onScroll);
    ImageLoaderClient.initialize();
  }

  void _onScroll() {
    final pixels = _controller.position.pixels;
    final max = _controller.position.maxScrollExtent;

    if (pixels > max - 300 && !_loadingMore) {
      _loadMore();
    }
  }

  void _generateUrls(int count) {
    final start = _urls.length;
    for (int i = start; i < start + count; i++) {
      final width = 200 + (i % 5) * 100;
      final height = 150 + (i % 7) * 80;
      _urls.add('https://picsum.photos/$width/$height?random=$i');
    }
  }

  void _loadMore() async {
    _loadingMore = true;
    await Future.delayed(const Duration(milliseconds: 300));
    if (mounted) {
      setState(() {
        _generateUrls(50);
      });
    }
    _loadingMore = false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView.builder(
      controller: _controller,
      itemCount: _urls.length,
      itemBuilder: (context, index) {
        final url = _urls[index];

        return FutureBuilder<ui.Image>(
          future: ImageLoaderClient.loadUiImageFromUrl(url: url, quality: DecodeQuality.fast),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return Container(
                margin: const EdgeInsets.all(8),
                color: Colors.grey[300],
                height: 200,
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }

            if (snapshot.hasError) {
              return Container(
                margin: const EdgeInsets.all(8),
                color: Colors.red[100],
                height: 200,
                child: Center(
                  child: Icon(Icons.error_outline, color: Colors.red[700]),
                ),
              );
            }

            final uiImage = snapshot.data!;
            final aspectRatio = uiImage.width / uiImage.height;

            return Container(
              margin: const EdgeInsets.all(8),
              child: AspectRatio(
                aspectRatio: aspectRatio,
                child: RawImage(
                  image: uiImage,
                  fit: BoxFit.cover,
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

// ========== TAB 2: Image.network ==========
class ImageNetworkTab extends StatefulWidget {
  const ImageNetworkTab({super.key});

  @override
  State<ImageNetworkTab> createState() => _ImageNetworkTabState();
}

class _ImageNetworkTabState extends State<ImageNetworkTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _controller = ScrollController();
  final List<String> _urls = [];
  bool _loadingMore = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _generateUrls(50);
    _controller.addListener(_onScroll);
  }

  void _onScroll() {
    final pixels = _controller.position.pixels;
    final max = _controller.position.maxScrollExtent;

    if (pixels > max - 300 && !_loadingMore) {
      _loadMore();
    }
  }

  void _generateUrls(int count) {
    final start = _urls.length;
    for (int i = start; i < start + count; i++) {
      final width = 200 + (i % 5) * 100;
      final height = 150 + (i % 7) * 80;
      _urls.add('https://picsum.photos/$width/$height?random=$i');
    }
  }

  void _loadMore() async {
    _loadingMore = true;
    await Future.delayed(const Duration(milliseconds: 300));
    if (mounted) {
      setState(() {
        _generateUrls(50);
      });
    }
    _loadingMore = false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView.builder(
      controller: _controller,
      itemCount: _urls.length,
      itemBuilder: (context, index) {
        final url = _urls[index];

        return Container(
          margin: const EdgeInsets.all(8),
          child: Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                color: Colors.grey[300],
                height: 200,
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Container(
                color: Colors.red[100],
                height: 200,
                child: Center(
                  child: Icon(Icons.error_outline, color: Colors.red[700]),
                ),
              );
            },
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}