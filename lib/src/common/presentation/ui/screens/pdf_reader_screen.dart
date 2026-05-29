import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PdfReaderScreen extends StatefulWidget {
  final String filePath;
  final String title;

  const PdfReaderScreen({
    super.key,
    required this.filePath,
    required this.title,
  });

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  static const _channel = MethodChannel('ethio_digital_library/pdf_renderer');
  final Map<int, Future<Uint8List>> _pageCache = {};
  late final Future<int> _pageCount;

  @override
  void initState() {
    super.initState();
    _pageCount = _channel.invokeMethod<int>(
      'pageCount',
      {'path': widget.filePath},
    ).then((count) => count ?? 0);
  }

  Future<Uint8List> _renderPage(int index, int width) {
    return _pageCache.putIfAbsent(index, () async {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'renderPage',
        {
          'path': widget.filePath,
          'page': index,
          'width': width,
        },
      );
      if (bytes == null) {
        throw StateError('Could not render PDF page.');
      }
      return bytes;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
      ),
      body: FutureBuilder<int>(
        future: _pageCount,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || (snapshot.data ?? 0) == 0) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Could not open this PDF file.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final pageCount = snapshot.data!;
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.floor();
              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: pageCount,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  return FutureBuilder<Uint8List>(
                    future: _renderPage(index, width),
                    builder: (context, pageSnapshot) {
                      if (pageSnapshot.connectionState !=
                          ConnectionState.done) {
                        return const AspectRatio(
                          aspectRatio: 8.5 / 11,
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (pageSnapshot.hasError) {
                        return const AspectRatio(
                          aspectRatio: 8.5 / 11,
                          child: Center(child: Text('Page failed to render')),
                        );
                      }
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Image.memory(
                          pageSnapshot.data!,
                          fit: BoxFit.fitWidth,
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
