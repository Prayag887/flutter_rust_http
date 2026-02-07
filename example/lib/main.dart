import 'package:flutter/material.dart';
import 'package:flutter_rust_http/flutter_rust_http.dart';

void main() {
  runApp(const MaterialApp(home: NewsFeedTest()));
}

class NewsFeedTest extends StatefulWidget {
  const NewsFeedTest({super.key});

  @override
  State<NewsFeedTest> createState() => _NewsFeedTestState();
}

class _NewsFeedTestState extends State<NewsFeedTest> {
  final ScrollController _controller = ScrollController();
  final List<String> _urls = [];
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _generateUrls(50); // initial batch
    _controller.addListener(_onScroll);
    ImageLoaderClient.initialize();
  }

  void _onScroll() {
    if (_controller.position.pixels >
        _controller.position.maxScrollExtent - 300 &&
        !_loadingMore) {
      _loadMore();
    }
  }

  void _generateUrls(int count) {
    // Random images from picsum.photos with varying dimensions
    final start = _urls.length;
    for (int i = start; i < start + count; i++) {
      final width = 200 + (i % 5) * 100;
      final height = 150 + (i % 7) * 80;
      _urls.add('https://picsum.photos/$width/$height?random=$i');
    }
  }

  void _loadMore() async {
    _loadingMore = true;
    await Future.delayed(const Duration(milliseconds: 300)); // simulate load
    setState(() {
      _generateUrls(50); // load 50 more
    });
    _loadingMore = false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ImageLoader NewsFeed Test')),
      body: ListView.builder(
        controller: _controller,
        itemCount: _urls.length,
        itemBuilder: (context, index) {
          final url = _urls[index];
          return FutureBuilder(
            future: ImageLoaderClient.loadThumbnail(
              url: url,
              maxDimension: 600,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return Container(
                  margin: const EdgeInsets.all(8),
                  color: Colors.grey[300],
                  height: 200,
                  child: const Center(child: CircularProgressIndicator()),
                );
              }

              if (snapshot.hasError) {
                return Container(
                  margin: const EdgeInsets.all(8),
                  color: Colors.red[100],
                  height: 200,
                  child: Center(
                    child: Text(
                      'Error: ${snapshot.error}',
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                );
              }

              final image = snapshot.data!;
              final aspectRatio = image.width / image.height;

              return Container(
                margin: const EdgeInsets.all(8),
                child: AspectRatio(
                  aspectRatio: aspectRatio,
                  child: Image.memory(
                    image.pixels,
                    fit: BoxFit.cover,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}