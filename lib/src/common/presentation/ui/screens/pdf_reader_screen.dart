import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/features/quiz/quiz.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PdfReaderScreen extends StatefulWidget {
  final String filePath;
  final String title;
  final String storageKey;
  final String? quizSheetId;

  const PdfReaderScreen({
    super.key,
    required this.filePath,
    required this.title,
    required this.storageKey,
    this.quizSheetId,
  });

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  static const _channel = MethodChannel('ethio_digital_library/pdf_renderer');
  static const _viewType = 'ethio_digital_library/native_pdf_view';
  static const _quizSource = GoogleSheetsQuizSource();

  late final String _readingPositionKey;

  int _currentPage = 0;
  int _pageCount = 0;
  int? _nativeViewId;
  bool _positionLoaded = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _readingPositionKey = 'reader_position:${base64Url.encode(
      utf8.encode(widget.storageKey),
    )}';
    _channel.setMethodCallHandler(_handleReaderEvent);
    unawaited(_loadReadingPosition());
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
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

  Future<dynamic> _handleReaderEvent(MethodCall call) async {
    final args = Map<String, dynamic>.from(call.arguments as Map? ?? {});
    final viewId = args['viewId'] as int?;
    if (viewId == null) return;
    if (_nativeViewId == null) {
      _nativeViewId = viewId;
    } else if (viewId != _nativeViewId) {
      return;
    }

    switch (call.method) {
      case 'readerReady':
        final pages = args['pages'] as int? ?? 0;
        if (!mounted) return;
        setState(() {
          _pageCount = pages;
          if (_pageCount > 0) {
            _currentPage = _currentPage.clamp(0, _pageCount - 1);
          }
        });
      case 'readerPageChanged':
        final page = args['page'] as int? ?? 0;
        final pages = args['pages'] as int? ?? _pageCount;
        if (!mounted) return;
        setState(() {
          _currentPage = page;
          _pageCount = pages;
        });
        unawaited(_saveReadingPosition(page));
      case 'readerFailed':
        if (!mounted) return;
        setState(() => _failed = true);
    }
  }

  Future<void> _jumpToPage() async {
    if (_pageCount <= 0 || _nativeViewId == null) return;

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
                            setDialogState(() {
                              selectedPage = value.round();
                            });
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
    await _channel.invokeMethod<void>(
      'goToPage',
      {
        'viewId': _nativeViewId,
        'page': target,
      },
    );
    unawaited(_saveReadingPosition(target));
  }

  @override
  Widget build(BuildContext context) {
    final darkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_quizSource.hasQuiz(widget.quizSheetId))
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
      body: _buildBody(darkMode),
    );
  }

  void _openQuiz() {
    final quizSheetId = widget.quizSheetId;
    if (!_quizSource.hasQuiz(quizSheetId)) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizScreen(
          quizSheetId: quizSheetId!,
          title: '${widget.title} Quiz',
        ),
      ),
    );
  }

  Widget _buildBody(bool darkMode) {
    if (!Platform.isAndroid) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'This reader is currently available on Android only.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_failed) {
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

    if (!_positionLoaded) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        AndroidView(
          key: ValueKey('native-pdf-reader-$darkMode'),
          viewType: _viewType,
          onPlatformViewCreated: (id) {
            _nativeViewId = id;
          },
          creationParams: {
            'path': widget.filePath,
            'initialPage': _currentPage,
            'darkMode': darkMode,
          },
          creationParamsCodec: const StandardMessageCodec(),
        ),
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
                  _pageCount > 0
                      ? 'Page ${_currentPage + 1} of $_pageCount'
                      : 'Loading',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
