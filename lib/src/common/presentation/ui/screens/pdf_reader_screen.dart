import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/ads/ads.dart';
import 'package:flutter_ebook_app/src/features/quiz/quiz.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PdfReaderScreen extends StatefulWidget {
  final String filePath;
  final String title;
  final String storageKey;
  final String? quiz;

  const PdfReaderScreen({
    super.key,
    required this.filePath,
    required this.title,
    required this.storageKey,
    this.quiz,
  });

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  static const _quizSource = GoogleSheetsQuizSource();
  static final _readerAccessKey = String.fromCharCodes(
    const [90, 88, 67, 70, 33, 64, 35, 36, 49, 50, 51, 52],
  );

  final PdfViewerController _controller = PdfViewerController();
  late final String _readingPositionKey;
  late final String _highlightsKey;

  int _currentPage = 0;
  int _pageCount = 0;
  bool _positionLoaded = false;
  bool _highlightsLoaded = false;
  List<_ReaderHighlight> _highlights = [];
  Map<int, List<PdfRect>> _highlightRectsByPage = const {};

  @override
  void initState() {
    super.initState();
    _readingPositionKey = 'reader_position:${base64Url.encode(
      utf8.encode(widget.storageKey),
    )}';
    _highlightsKey = 'reader_highlights:${base64Url.encode(
      utf8.encode(widget.storageKey),
    )}';
    unawaited(_loadReadingPosition());
    unawaited(_loadHighlights());
  }

  Future<void> _loadReadingPosition() async {
    final prefs = await SharedPreferences.getInstance();
    final page = prefs.getInt(_readingPositionKey) ?? 0;
    if (!mounted) return;
    setState(() {
      _currentPage = page;
      _positionLoaded = true;
    });
  }

  Future<void> _saveReadingPosition(int page) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_readingPositionKey, page);
  }

  Future<void> _loadHighlights() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_highlightsKey);
    var highlights = <_ReaderHighlight>[];
    if (stored != null) {
      try {
        highlights = (jsonDecode(stored) as List<dynamic>)
            .map(
              (item) => _ReaderHighlight.fromJson(
                item as Map<String, dynamic>,
              ),
            )
            .toList();
      } on FormatException {
        // Ignore malformed local data and let the reader start cleanly.
      }
    }
    if (!mounted) return;
    setState(() {
      _highlights = highlights;
      _rebuildHighlightPageIndex();
      _highlightsLoaded = true;
    });
  }

  Future<void> _saveHighlights() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _highlightsKey,
      jsonEncode(_highlights.map((highlight) => highlight.toJson()).toList()),
    );
  }

  void _rebuildHighlightPageIndex() {
    final pages = <int, List<PdfRect>>{};
    for (final highlight in _highlights) {
      for (final rect in highlight.rects) {
        pages.putIfAbsent(rect.pageNumber, () => []).add(rect.bounds);
      }
    }
    _highlightRectsByPage = pages;
  }

  void _customizeContextMenu(
    PdfViewerContextMenuBuilderParams params,
    List<ContextMenuButtonItem> items,
  ) {
    if (!params.textSelectionDelegate.hasSelectedText) return;
    items.insert(
      0,
      ContextMenuButtonItem(
        label: 'Highlight',
        onPressed: () {
          params.dismissContextMenu();
          unawaited(_addHighlight(params.textSelectionDelegate));
        },
      ),
    );
  }

  Future<void> _addHighlight(PdfTextSelectionDelegate selection) async {
    final ranges = await selection.getSelectedTextRanges();
    final text = (await selection.getSelectedText()).trim();
    final rects = <_StoredHighlightRect>[];
    for (final range in ranges) {
      for (final fragment in range.enumerateFragmentBoundingRects()) {
        rects.add(_StoredHighlightRect(range.pageNumber, fragment.bounds));
      }
    }
    if (rects.isEmpty || !mounted) return;

    setState(() {
      _highlights = [
        ..._highlights,
        _ReaderHighlight(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          text: text,
          createdAt: DateTime.now(),
          rects: rects,
        ),
      ];
      _rebuildHighlightPageIndex();
    });
    await _saveHighlights();
    await selection.clearTextSelection();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Highlight saved')),
    );
  }

  Future<void> _removeHighlight(String id) async {
    setState(() {
      _highlights = _highlights.where((item) => item.id != id).toList();
      _rebuildHighlightPageIndex();
    });
    await _saveHighlights();
  }

  void _paintHighlights(Canvas canvas, Rect pageRect, PdfPage page) {
    final rects = _highlightRectsByPage[page.pageNumber];
    if (rects == null) return;
    final paint = Paint()
      ..color = const Color(0x66FFEB3B)
      ..style = PaintingStyle.fill;
    for (final rect in rects) {
      canvas.drawRect(
        rect.toRectInDocument(page: page, pageRect: pageRect),
        paint,
      );
    }
  }

  void _paintDarkPage(Canvas canvas, Rect pageRect, PdfPage _) {
    canvas.drawRect(
      pageRect,
      Paint()
        ..color = Colors.white
        ..blendMode = BlendMode.difference,
    );
  }

  Future<void> _showHighlights() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.62,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Highlights',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        Text('${_highlights.length}'),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: _highlights.isEmpty
                        ? const Center(child: Text('No highlights yet'))
                        : ListView.separated(
                            itemCount: _highlights.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final highlight = _highlights[index];
                              final page = highlight.firstPage;
                              return ListTile(
                                leading: const Icon(Icons.highlight_rounded),
                                title: Text(
                                  highlight.text.isEmpty
                                      ? 'Highlighted text'
                                      : highlight.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text('Page $page'),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  unawaited(
                                    _controller.goToPage(pageNumber: page),
                                  );
                                },
                                trailing: IconButton(
                                  tooltip: 'Remove highlight',
                                  icon:
                                      const Icon(Icons.delete_outline_rounded),
                                  onPressed: () async {
                                    await _removeHighlight(highlight.id);
                                    if (sheetContext.mounted) {
                                      setSheetState(() {});
                                    }
                                  },
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _handleViewerReady(
    PdfDocument document,
    PdfViewerController _,
  ) {
    if (!mounted) return;
    setState(() {
      _pageCount = document.pages.length;
      if (_pageCount > 0) {
        _currentPage = _currentPage.clamp(0, _pageCount - 1);
      }
    });
  }

  void _handlePageChanged(int? pageNumber) {
    if (pageNumber == null) return;
    final page = pageNumber - 1;
    if (page < 0 || page == _currentPage) return;
    if (mounted) setState(() => _currentPage = page);
    unawaited(_saveReadingPosition(page));
  }

  Future<void> _jumpToPage() async {
    if (_pageCount <= 0 || !_controller.isReady) return;

    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        var selectedPage = _currentPage.clamp(0, _pageCount - 1);
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Go to page'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Page ${selectedPage + 1} of $_pageCount',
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
                            : () => setDialogState(() => selectedPage -= 1),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Slider(
                          value: selectedPage.toDouble(),
                          max: (_pageCount - 1).toDouble(),
                          divisions: _pageCount > 1 ? _pageCount - 1 : null,
                          label: '${selectedPage + 1}',
                          onChanged: (value) {
                            setDialogState(() => selectedPage = value.round());
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next page',
                        onPressed: selectedPage == _pageCount - 1
                            ? null
                            : () => setDialogState(() => selectedPage += 1),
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
                  onPressed: () => Navigator.pop(dialogContext, selectedPage),
                  child: const Text('Go'),
                ),
              ],
            );
          },
        );
      },
    );

    if (page == null) return;
    final target = page.clamp(0, _pageCount - 1);
    await _controller.goToPage(pageNumber: target + 1);
    if (mounted) setState(() => _currentPage = target);
    unawaited(_saveReadingPosition(target));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: _highlights.isEmpty
                ? 'Highlights'
                : 'Highlights (${_highlights.length})',
            onPressed: _highlightsLoaded ? _showHighlights : null,
            icon: Badge(
              isLabelVisible: _highlights.isNotEmpty,
              label: Text('${_highlights.length}'),
              child: const Icon(Icons.highlight_rounded),
            ),
          ),
          if (_quizSource.hasQuiz(widget.quiz))
            IconButton(
              tooltip: 'Quiz',
              onPressed: _openQuizMode,
              icon: const Icon(Icons.quiz_rounded),
            ),
          if (_pageCount > 0)
            IconButton(
              tooltip: 'Go to page',
              onPressed: _jumpToPage,
              icon: const Icon(Icons.format_list_numbered_rounded),
            ),
        ],
      ),
      body: _positionLoaded && _highlightsLoaded
          ? _buildReader(Theme.of(context).brightness == Brightness.dark)
          : const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildReader(bool darkMode) {
    final viewer = PdfViewer.file(
      widget.filePath,
      controller: _controller,
      initialPageNumber: _currentPage + 1,
      passwordProvider: () => _readerAccessKey,
      params: PdfViewerParams(
        backgroundColor:
            darkMode ? const Color(0xFF121212) : const Color(0xFFE4E7EB),
        pageDropShadow: darkMode
            ? null
            : const BoxShadow(
                color: Colors.black38,
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
        scrollPhysics: const BouncingScrollPhysics(),
        scrollPhysicsScale: const BouncingScrollPhysics(),
        maxImageBytesCachedOnMemory: 64 * 1024 * 1024,
        onViewerReady: _handleViewerReady,
        onPageChanged: _handlePageChanged,
        textSelectionParams: const PdfTextSelectionParams(
          enableSelectionHandles: true,
          showContextMenuAutomatically: true,
        ),
        customizeContextMenuItems: _customizeContextMenu,
        pagePaintCallbacks: [
          if (darkMode) _paintDarkPage,
          _paintHighlights,
        ],
      ),
    );

    return Column(
      children: [
        if (_pageCount > 0)
          const AdaptiveAdBanner(
            placement: AdBannerPlacement.reader,
            loadDelay: Duration(milliseconds: 350),
            useStandardAnchoredSize: true,
          ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: viewer),
              Positioned(
                left: 0,
                right: 0,
                bottom: 18,
                child: IgnorePointer(
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surface
                            .withValues(alpha: 0.9),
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
                          _pageCount > 0
                              ? 'Page ${_currentPage + 1} of $_pageCount'
                              : 'Loading',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openQuizMode() async {
    final quiz = widget.quiz;
    if (!_quizSource.hasQuiz(quiz)) return;
    final mode = await showModalBottomSheet<_QuizMode>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Solo quiz'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheetContext, _QuizMode.solo),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: const Text('Play with friends'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(sheetContext, _QuizMode.multiplayer),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || mode == null) return;
    final title = '${widget.title} Quiz';
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => mode == _QuizMode.solo
            ? QuizScreen(quiz: quiz!, title: title)
            : MultiplayerQuizHomeScreen(quiz: quiz!, title: title),
      ),
    );
  }
}

enum _QuizMode { solo, multiplayer }

class _ReaderHighlight {
  const _ReaderHighlight({
    required this.id,
    required this.text,
    required this.createdAt,
    required this.rects,
  });

  factory _ReaderHighlight.fromJson(Map<String, dynamic> json) {
    return _ReaderHighlight(
      id: json['id'] as String,
      text: json['text'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      rects: (json['rects'] as List<dynamic>)
          .map(
            (item) => _StoredHighlightRect.fromJson(
              item as Map<String, dynamic>,
            ),
          )
          .toList(),
    );
  }

  final String id;
  final String text;
  final DateTime createdAt;
  final List<_StoredHighlightRect> rects;

  int get firstPage => rects
      .map((rect) => rect.pageNumber)
      .reduce((first, page) => page < first ? page : first);

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'rects': rects.map((rect) => rect.toJson()).toList(),
      };
}

class _StoredHighlightRect {
  const _StoredHighlightRect(this.pageNumber, this.bounds);

  factory _StoredHighlightRect.fromJson(Map<String, dynamic> json) {
    return _StoredHighlightRect(
      json['page'] as int,
      PdfRect(
        (json['left'] as num).toDouble(),
        (json['top'] as num).toDouble(),
        (json['right'] as num).toDouble(),
        (json['bottom'] as num).toDouble(),
      ),
    );
  }

  final int pageNumber;
  final PdfRect bounds;

  Map<String, dynamic> toJson() => {
        'page': pageNumber,
        'left': bounds.left,
        'top': bounds.top,
        'right': bounds.right,
        'bottom': bounds.bottom,
      };
}
