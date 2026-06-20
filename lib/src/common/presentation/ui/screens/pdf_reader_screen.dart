import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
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

  int _currentPage = 0;
  int _pageCount = 0;
  bool _positionLoaded = false;

  @override
  void initState() {
    super.initState();
    _readingPositionKey = 'reader_position:${base64Url.encode(
      utf8.encode(widget.storageKey),
    )}';
    unawaited(_loadReadingPosition());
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
          if (_quizSource.hasQuiz(widget.quiz))
            IconButton(
              tooltip: 'Quiz',
              onPressed: _openQuiz,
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
      body: _positionLoaded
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
        backgroundColor: darkMode ? Colors.white : const Color(0xFFE4E7EB),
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
      ),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: darkMode
              ? ColorFiltered(
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.difference,
                  ),
                  child: viewer,
                )
              : viewer,
        ),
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
    );
  }

  void _openQuiz() {
    final quiz = widget.quiz;
    if (!_quizSource.hasQuiz(quiz)) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizScreen(
          quiz: quiz!,
          title: '${widget.title} Quiz',
        ),
      ),
    );
  }
}
