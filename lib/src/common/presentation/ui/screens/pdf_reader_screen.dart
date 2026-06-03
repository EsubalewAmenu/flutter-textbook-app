import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PdfReaderScreen extends StatefulWidget {
  final String filePath;
  final String title;
  final String storageKey;

  const PdfReaderScreen({
    super.key,
    required this.filePath,
    required this.title,
    required this.storageKey,
  });

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  static const _channel = MethodChannel('ethio_digital_library/pdf_renderer');
  static const _highlightWidth = 18.0;
  static const _highlightColors = <Color>[
    Color(0xFFFFE45C),
    Color(0xFF7CFF8A),
    Color(0xFF64D8FF),
    Color(0xFFFF9BD2),
  ];

  final Map<String, Future<_RenderedPage>> _pageCache = {};
  final Map<int, List<_HighlightStroke>> _highlights = {};
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _pageKeys = {};
  Timer? _renderIdleTimer;

  late final Future<int> _pageCount;
  late final String _highlightStorageKey;
  late final String _readingPositionKey;

  int _currentPage = 0;
  int _initialPage = 0;
  bool _readerReady = false;
  bool _didRestoreScrollPosition = false;
  bool _deferPageRendering = false;
  bool _highlightMode = false;
  double _zoomScale = 1;
  Color _highlightColor = _highlightColors.first;
  _HighlightStroke? _activeStroke;

  @override
  void initState() {
    super.initState();
    _highlightStorageKey = 'reader_marks:${base64Url.encode(
      utf8.encode(widget.storageKey),
    )}';
    _readingPositionKey = 'reader_position:${base64Url.encode(
      utf8.encode(widget.storageKey),
    )}';
    _pageCount = _channel.invokeMethod<int>(
      'pageCount',
      {'path': widget.filePath},
    ).then((count) => count ?? 0);
    unawaited(_loadReadingPosition());
    unawaited(_loadHighlights());
  }

  @override
  void dispose() {
    _renderIdleTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadReadingPosition() async {
    final prefs = await SharedPreferences.getInstance();
    final page = prefs.getInt(_readingPositionKey) ?? 0;
    if (!mounted) return;
    setState(() {
      _initialPage = page;
      _currentPage = page;
      _readerReady = true;
      _didRestoreScrollPosition = false;
    });
  }

  Future<void> _saveReadingPosition(int page) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_readingPositionKey, page);
  }

  GlobalKey _pageKey(int page) {
    return _pageKeys.putIfAbsent(page, GlobalKey.new);
  }

  double _estimatedPageExtent(BuildContext context) {
    final width =
        math.max(MediaQuery.sizeOf(context).width - 24, 320.0) * _zoomScale;
    return (width / (8.5 / 11)) + 16;
  }

  void _restoreScrollPosition(BuildContext context, int page) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _didRestoreScrollPosition) return;
      _scrollToPage(context, page, animate: false);
      _didRestoreScrollPosition = true;
    });
  }

  Future<void> _scrollToPage(
    BuildContext context,
    int page, {
    bool animate = true,
  }) async {
    setState(() {
      _currentPage = page;
      _activeStroke = null;
    });
    unawaited(_saveReadingPosition(page));

    final pageContext = _pageKeys[page]?.currentContext;
    if (pageContext == null) {
      final offset = page * _estimatedPageExtent(context);
      if (!_scrollController.hasClients) return;
      final clampedOffset = offset.clamp(
        _scrollController.position.minScrollExtent,
        _scrollController.position.maxScrollExtent,
      );
      if (animate) {
        await _scrollController.animateTo(
          clampedOffset,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollController.jumpTo(clampedOffset);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final builtContext = _pageKeys[page]?.currentContext;
        if (!mounted || builtContext == null) return;
        Scrollable.ensureVisible(
          builtContext,
          alignment: 0.02,
        );
      });
      return;
    }

    await Scrollable.ensureVisible(
      pageContext,
      duration: animate ? const Duration(milliseconds: 280) : Duration.zero,
      curve: Curves.easeOutCubic,
      alignment: 0.02,
    );
  }

  void _updateCurrentPageFromScroll() {
    if (!_readerReady || !_scrollController.hasClients) return;

    var nearestPage = _currentPage;
    var nearestDistance = double.infinity;
    for (final entry in _pageKeys.entries) {
      final context = entry.value.currentContext;
      if (context == null) continue;
      final renderObject = context.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.attached) continue;

      final top = renderObject.localToGlobal(Offset.zero).dy;
      final distance = top.abs();
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestPage = entry.key;
      }
    }

    if (nearestPage == _currentPage) return;
    setState(() {
      _currentPage = nearestPage;
      _activeStroke = null;
    });
    unawaited(_saveReadingPosition(nearestPage));
  }

  void _pauseRenderingDuringScroll() {
    _renderIdleTimer?.cancel();
    if (!_deferPageRendering) {
      setState(() => _deferPageRendering = true);
    }
    _renderIdleTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() => _deferPageRendering = false);
    });
  }

  Future<_RenderedPage> _renderPage(int index, int width) {
    final key = '$index:$width';
    return _pageCache.putIfAbsent(key, () async {
      final bytes = await _channel.invokeMethod<Uint8List>(
        'renderPage',
        {
          'path': widget.filePath,
          'page': index,
          'width': width,
        },
      );
      if (bytes == null) {
        throw StateError('Could not render this page.');
      }
      final image = await _decodeImage(bytes);
      final pixelWidth = image.width;
      final pixelHeight = image.height;
      image.dispose();
      return _RenderedPage(
        bytes: bytes,
        width: pixelWidth,
        height: pixelHeight,
      );
    });
  }

  Future<ui.Image> _decodeImage(Uint8List bytes) async {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, completer.complete);
    return completer.future;
  }

  Future<void> _loadHighlights() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_highlightStorageKey);
    if (raw == null || raw.isEmpty) return;

    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final restored = <int, List<_HighlightStroke>>{};
    for (final entry in decoded.entries) {
      final page = int.tryParse(entry.key);
      final strokesJson = entry.value;
      if (page == null || strokesJson is! List) continue;
      restored[page] = strokesJson
          .whereType<Map<String, dynamic>>()
          .map(_HighlightStroke.fromJson)
          .toList();
    }

    if (!mounted) return;
    setState(() {
      _highlights
        ..clear()
        ..addAll(restored);
    });
  }

  Future<void> _saveHighlights() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = _highlights.map(
      (page, strokes) => MapEntry(
        '$page',
        strokes.map((stroke) => stroke.toJson()).toList(),
      ),
    );
    await prefs.setString(_highlightStorageKey, jsonEncode(encoded));
  }

  void _startHighlight(int page, Offset localPosition, Size size) {
    if (!_highlightMode) return;
    final point = _normalize(localPosition, size);
    final stroke = _HighlightStroke(
      colorValue: _highlightColor.toARGB32(),
      width: _highlightWidth,
      points: [point],
    );
    setState(() {
      _activeStroke = stroke;
      _highlights.putIfAbsent(page, () => []).add(stroke);
    });
  }

  void _appendHighlight(int page, Offset localPosition, Size size) {
    final stroke = _activeStroke;
    if (!_highlightMode || stroke == null) return;
    setState(() {
      stroke.points.add(_normalize(localPosition, size));
    });
  }

  void _endHighlight() {
    if (_activeStroke == null) return;
    _activeStroke = null;
    unawaited(_saveHighlights());
  }

  Offset _normalize(Offset point, Size size) {
    final dx = (point.dx / size.width).clamp(0.0, 1.0);
    final dy = (point.dy / size.height).clamp(0.0, 1.0);
    return Offset(dx, dy);
  }

  void _undoPageHighlight() {
    final strokes = _highlights[_currentPage];
    if (strokes == null || strokes.isEmpty) return;
    setState(() {
      strokes.removeLast();
      if (strokes.isEmpty) _highlights.remove(_currentPage);
    });
    unawaited(_saveHighlights());
  }

  void _clearPageHighlights() {
    if (!(_highlights[_currentPage]?.isNotEmpty ?? false)) return;
    setState(() {
      _highlights.remove(_currentPage);
    });
    unawaited(_saveHighlights());
  }

  Future<void> _jumpToPage(int pageCount) async {
    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        var selectedPage = _currentPage;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Go to page'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Page ${selectedPage + 1} of $pageCount',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous page',
                        onPressed: selectedPage == 0
                            ? null
                            : () {
                                setDialogState(() => selectedPage -= 1);
                              },
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Slider(
                          value: selectedPage.toDouble(),
                          max: (pageCount - 1).toDouble(),
                          divisions: pageCount > 1 ? pageCount - 1 : null,
                          label: '${selectedPage + 1}',
                          onChanged: (value) {
                            setDialogState(() {
                              selectedPage = value.round();
                            });
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next page',
                        onPressed: selectedPage == pageCount - 1
                            ? null
                            : () {
                                setDialogState(() => selectedPage += 1);
                              },
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, selectedPage);
                  },
                  child: const Text('Go'),
                ),
              ],
            );
          },
        );
      },
    );

    if (page == null) return;
    final target = page.clamp(0, pageCount - 1);
    if (!mounted) return;
    await _scrollToPage(context, target);
  }

  Future<void> _showZoomControls() async {
    final scale = await showDialog<double>(
      context: context,
      builder: (dialogContext) {
        var selectedScale = _zoomScale;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final percent = (selectedScale * 100).round();
            return AlertDialog(
              title: const Text('Zoom'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$percent%',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Zoom out',
                        onPressed: selectedScale <= 1
                            ? null
                            : () {
                                setDialogState(() {
                                  selectedScale =
                                      (selectedScale - 0.25).clamp(1.0, 3.0);
                                });
                              },
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      Expanded(
                        child: Slider(
                          value: selectedScale,
                          min: 1,
                          max: 3,
                          divisions: 8,
                          label: '$percent%',
                          onChanged: (value) {
                            setDialogState(() {
                              selectedScale = value;
                            });
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Zoom in',
                        onPressed: selectedScale >= 3
                            ? null
                            : () {
                                setDialogState(() {
                                  selectedScale =
                                      (selectedScale + 0.25).clamp(1.0, 3.0);
                                });
                              },
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, 1),
                  child: const Text('Reset'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, selectedScale),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    if (scale == null) return;
    final targetPage = _currentPage;
    setState(() {
      _zoomScale = scale;
      if (_zoomScale > 1) {
        _highlightMode = false;
        _activeStroke = null;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_scrollToPage(context, targetPage, animate: false));
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int>(
      future: _pageCount,
      builder: (context, snapshot) {
        final pageCount = snapshot.data ?? 0;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (pageCount > 0)
                IconButton(
                  tooltip: 'Go to page',
                  onPressed: () => _jumpToPage(pageCount),
                  icon: const Icon(Icons.format_list_numbered_rounded),
                ),
              if (pageCount > 0)
                IconButton(
                  tooltip: 'Zoom',
                  onPressed: _showZoomControls,
                  icon: Icon(
                    Icons.zoom_out_map_rounded,
                    color: _zoomScale > 1
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                ),
              PopupMenuButton<Color>(
                tooltip: 'Highlight color',
                onSelected: (color) {
                  setState(() {
                    _highlightColor = color;
                    _highlightMode = true;
                    _zoomScale = 1;
                  });
                },
                itemBuilder: (context) {
                  return [
                    for (final color in _highlightColors)
                      PopupMenuItem<Color>(
                        value: color,
                        child: Row(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.black.withValues(alpha: 0.16),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Text('Marker'),
                          ],
                        ),
                      ),
                  ];
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.palette_outlined,
                    color: _highlightMode ? _highlightColor : null,
                  ),
                ),
              ),
              IconButton(
                tooltip: _highlightMode ? 'Stop highlighting' : 'Highlight',
                onPressed: () {
                  setState(() {
                    _highlightMode = !_highlightMode;
                    if (_highlightMode) {
                      _zoomScale = 1;
                    }
                  });
                },
                icon: Icon(
                  _highlightMode ? Icons.brush_rounded : Icons.brush_outlined,
                  color: _highlightMode ? _highlightColor : null,
                ),
              ),
              if (_highlightMode)
                IconButton(
                  tooltip: 'Undo page highlight',
                  onPressed: _undoPageHighlight,
                  icon: const Icon(Icons.undo_rounded),
                ),
              if (_highlightMode)
                IconButton(
                  tooltip: 'Clear page highlights',
                  onPressed: _clearPageHighlights,
                  icon: const Icon(Icons.layers_clear_outlined),
                ),
            ],
          ),
          body: _buildBody(snapshot),
        );
      },
    );
  }

  Widget _buildBody(AsyncSnapshot<int> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError || (snapshot.data ?? 0) == 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Could not open this book.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final pageCount = snapshot.data!;
    if (!_readerReady) {
      return const Center(child: CircularProgressIndicator());
    }

    final initialPage = _initialPage.clamp(0, pageCount - 1);
    if (!_didRestoreScrollPosition) {
      _currentPage = initialPage;
      _restoreScrollPosition(context, initialPage);
    }
    if (_initialPage != initialPage) {
      unawaited(_saveReadingPosition(initialPage));
    }

    final readerList = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _updateCurrentPageFromScroll();
        if (notification is ScrollStartNotification ||
            notification is ScrollUpdateNotification ||
            notification is OverscrollNotification) {
          _pauseRenderingDuringScroll();
        }
        return false;
      },
      child: ListView.separated(
        controller: _scrollController,
        cacheExtent: 120,
        physics: _highlightMode
            ? const NeverScrollableScrollPhysics()
            : const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 96),
        itemCount: pageCount,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (context, index) {
          return KeyedSubtree(
            key: _pageKey(index),
            child: _ReaderPage(
              filePath: widget.filePath,
              pageIndex: index,
              renderPage: _renderPage,
              highlights: _highlights[index] ?? const [],
              highlightMode: _highlightMode,
              darkMode: Theme.of(context).brightness == Brightness.dark,
              renderEnabled:
                  !_deferPageRendering || (index - _currentPage).abs() <= 1,
              onHighlightStart: _startHighlight,
              onHighlightUpdate: _appendHighlight,
              onHighlightEnd: _endHighlight,
            ),
          );
        },
      ),
    );

    final readerSurface = LayoutBuilder(
      builder: (context, constraints) {
        if (_zoomScale <= 1) return readerList;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: constraints.maxWidth * _zoomScale,
            height: constraints.maxHeight,
            child: readerList,
          ),
        );
      },
    );

    return Stack(
      children: [
        readerSurface,
        Positioned(
          left: 0,
          right: 0,
          bottom: 18,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surface
                    .withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Text(
                  'Page ${_currentPage + 1} of $pageCount',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
        if (_highlightMode)
          Positioned(
            left: 16,
            right: 16,
            bottom: 70,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _highlightColor.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Text(
                  'Highlight mode is on',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ReaderPage extends StatelessWidget {
  final String filePath;
  final int pageIndex;
  final Future<_RenderedPage> Function(int index, int width) renderPage;
  final List<_HighlightStroke> highlights;
  final bool highlightMode;
  final bool darkMode;
  final bool renderEnabled;
  final void Function(int page, Offset localPosition, Size size)
      onHighlightStart;
  final void Function(int page, Offset localPosition, Size size)
      onHighlightUpdate;
  final VoidCallback onHighlightEnd;

  const _ReaderPage({
    required this.filePath,
    required this.pageIndex,
    required this.renderPage,
    required this.highlights,
    required this.highlightMode,
    required this.darkMode,
    required this.renderEnabled,
    required this.onHighlightStart,
    required this.onHighlightUpdate,
    required this.onHighlightEnd,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final logicalWidth = math.max(constraints.maxWidth - 24, 320.0);
        final renderWidth =
            (logicalWidth * devicePixelRatio).round().clamp(720, 1900);
        final placeholderHeight = logicalWidth / (8.5 / 11);

        if (!renderEnabled) {
          return _PageShell(
            width: logicalWidth,
            height: placeholderHeight,
            darkMode: darkMode,
            child: const SizedBox.shrink(),
          );
        }

        return FutureBuilder<_RenderedPage>(
          future: renderPage(pageIndex, renderWidth),
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return _PageShell(
                width: logicalWidth,
                height: placeholderHeight,
                darkMode: darkMode,
                child: const Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError || snapshot.data == null) {
              return _PageShell(
                width: logicalWidth,
                height: placeholderHeight,
                darkMode: darkMode,
                child: const Center(child: Text('Page failed to render')),
              );
            }

            final page = snapshot.data!;
            final pageWidth = logicalWidth;
            final pageHeight = pageWidth / page.aspectRatio;

            return _PageShell(
              width: pageWidth,
              height: pageHeight,
              darkMode: darkMode,
              child: _HighlightablePageImage(
                page: page,
                pageIndex: pageIndex,
                highlights: highlights,
                highlightMode: highlightMode,
                darkMode: darkMode,
                onHighlightStart: onHighlightStart,
                onHighlightUpdate: onHighlightUpdate,
                onHighlightEnd: onHighlightEnd,
              ),
            );
          },
        );
      },
    );
  }
}

class _PageShell extends StatelessWidget {
  final double width;
  final double height;
  final bool darkMode;
  final Widget child;

  const _PageShell({
    required this.width,
    required this.height,
    required this.darkMode,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: darkMode ? const Color(0xFF111111) : Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: darkMode ? 0.34 : 0.18,
              ),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SizedBox(
          width: width,
          height: height,
          child: child,
        ),
      ),
    );
  }
}

class _HighlightablePageImage extends StatelessWidget {
  final _RenderedPage page;
  final int pageIndex;
  final List<_HighlightStroke> highlights;
  final bool highlightMode;
  final bool darkMode;
  final void Function(int page, Offset localPosition, Size size)
      onHighlightStart;
  final void Function(int page, Offset localPosition, Size size)
      onHighlightUpdate;
  final VoidCallback onHighlightEnd;

  const _HighlightablePageImage({
    required this.page,
    required this.pageIndex,
    required this.highlights,
    required this.highlightMode,
    required this.darkMode,
    required this.onHighlightStart,
    required this.onHighlightUpdate,
    required this.onHighlightEnd,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: highlightMode
              ? (details) {
                  onHighlightStart(pageIndex, details.localPosition, size);
                }
              : null,
          onPanUpdate: highlightMode
              ? (details) {
                  onHighlightUpdate(pageIndex, details.localPosition, size);
                }
              : null,
          onPanEnd: highlightMode ? (_) => onHighlightEnd() : null,
          onPanCancel: highlightMode ? onHighlightEnd : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(
                page.bytes,
                fit: BoxFit.fill,
                colorBlendMode: darkMode ? BlendMode.difference : null,
                color: darkMode ? Colors.white : null,
                filterQuality: FilterQuality.high,
                gaplessPlayback: true,
              ),
              CustomPaint(
                painter: _HighlightPainter(highlights: highlights),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HighlightPainter extends CustomPainter {
  final List<_HighlightStroke> highlights;

  const _HighlightPainter({required this.highlights});

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in highlights) {
      if (stroke.points.length < 2) continue;
      final paint = Paint()
        ..color = Color(stroke.colorValue).withValues(alpha: 0.42)
        ..strokeWidth = stroke.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..blendMode = BlendMode.multiply;

      final path = Path()
        ..moveTo(
          stroke.points.first.dx * size.width,
          stroke.points.first.dy * size.height,
        );
      for (final point in stroke.points.skip(1)) {
        path.lineTo(point.dx * size.width, point.dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _HighlightPainter oldDelegate) {
    return true;
  }
}

class _RenderedPage {
  final Uint8List bytes;
  final int width;
  final int height;

  const _RenderedPage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  double get aspectRatio => width / height;
}

class _HighlightStroke {
  final int colorValue;
  final double width;
  final List<Offset> points;

  const _HighlightStroke({
    required this.colorValue,
    required this.width,
    required this.points,
  });

  factory _HighlightStroke.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['points'];
    return _HighlightStroke(
      colorValue: json['color'] as int? ?? Colors.yellow.toARGB32(),
      width: (json['width'] as num?)?.toDouble() ?? 18,
      points: rawPoints is List
          ? rawPoints
              .whereType<List<dynamic>>()
              .where((point) => point.length == 2)
              .map(
                (point) => Offset(
                  (point[0] as num).toDouble(),
                  (point[1] as num).toDouble(),
                ),
              )
              .toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'color': colorValue,
      'width': width,
      'points': points.map((point) => [point.dx, point.dy]).toList(),
    };
  }
}
