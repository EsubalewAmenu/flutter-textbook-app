import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class DownloadAlert extends ConsumerStatefulWidget {
  final String url;
  final String name;
  final String image;
  final String id;
  final String originalFileName;
  final String? quiz;

  const DownloadAlert({
    super.key,
    required this.url,
    required this.name,
    required this.image,
    required this.id,
    this.originalFileName = '',
    this.quiz,
  });

  static Future show({
    required BuildContext context,
    required String url,
    required String name,
    required String image,
    required String id,
    String originalFileName = '',
    String? quiz,
  }) async {
    return showDialog(
      barrierDismissible: false,
      context: context,
      builder: (context) => DownloadAlert(
        url: url,
        name: name,
        image: image,
        id: id,
        originalFileName: originalFileName,
        quiz: quiz,
      ),
    );
  }

  @override
  _DownloadAlertState createState() => _DownloadAlertState();
}

class _DownloadAlertState extends ConsumerState<DownloadAlert> {
  static const _channel = MethodChannel('ethio_digital_library/pdf_renderer');

  late final Dio dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 60),
      sendTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(minutes: 10),
      followRedirects: true,
      headers: const {
        'accept': 'application/pdf,*/*',
        'user-agent': 'Mozilla/5.0 FlutterEbookApp',
      },
    ),
  );
  int received = 0;
  String progress = '0';
  int total = 0;
  final CancelToken _cancelToken = CancelToken();
  String? _filePath;
  bool _cancelRequested = false;

  String get downloadUrl => _resolveDownloadUrl(widget.url);

  String get fileName {
    final safeId = widget.id.replaceAll(RegExp('[^a-zA-Z0-9_-]+'), '_');
    final safeName = widget.name
        .replaceAll(RegExp('[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp('_+'), '_')
        .replaceAll(RegExp('^_|_\$'), '');
    return '${safeId}_$safeName';
  }

  Future<void> createFile() async {
    final appDocDir = Platform.isAndroid
        ? await getExternalStorageDirectory()
        : await getApplicationDocumentsDirectory();

    final String dirPath = path.join(appDocDir!.path, appName);
    Directory(dirPath).createSync(recursive: true);
    final String filePath = path.join(dirPath, '$fileName.pdf');
    _filePath = filePath;
    final File file = File(filePath);
    if (!await file.exists()) {
      await file.create();
    } else {
      await file.delete();
      await file.create();
    }

    download(filePath: filePath);
  }

  Future<void> download({required String filePath}) async {
    if (downloadUrl.isEmpty) {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
      if (!mounted) return;
      Navigator.pop(context);
      context.showSnackBarUsingText(
        'This chapter is not available yet.',
      );
      return;
    }

    if (Platform.isAndroid) {
      await _downloadWithAndroidManager(filePath: filePath);
      return;
    }

    final tempPath = '$filePath.part';
    try {
      await dio.download(
        downloadUrl,
        tempPath,
        cancelToken: _cancelToken,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const {
            'accept-encoding': 'identity',
          },
        ),
        onReceiveProgress: (receivedBytes, totalBytes) {
          setState(() {
            received = receivedBytes;
            total = totalBytes;
            progress =
                total > 0 ? (received / total * 100).toStringAsFixed(0) : '0';
          });

          // The book is saved after Dio finishes and the .part file is renamed.
        },
      );
      if (_cancelRequested) {
        for (final failedPath in [filePath, tempPath]) {
          final file = File(failedPath);
          if (await file.exists()) await file.delete();
        }
        return;
      }
      final tempFile = File(tempPath);
      if (await tempFile.exists()) {
        final bytes = await tempFile.length();
        if (bytes > 0) {
          final file = File(filePath);
          if (await file.exists()) {
            await file.delete();
          }
          await tempFile.rename(filePath);
          final size = formatBytes(bytes, 1);
          final book = {
            'id': widget.id,
            'path': filePath,
            'image': widget.image,
            'size': size,
            'name': widget.name,
            'originalFileName': widget.originalFileName,
            'quiz': widget.quiz,
          };

          ref.read(downloadsNotifierProvider.notifier).addBook(book, widget.id);
          if (mounted) Navigator.pop(context, size);
        }
      }
    } on DioException catch (error) {
      for (final failedPath in [filePath, tempPath]) {
        final file = File(failedPath);
        if (await file.exists()) {
          await file.delete();
        }
      }
      if (!mounted || _cancelRequested || CancelToken.isCancel(error)) return;
      Navigator.pop(context);
      context.showSnackBarUsingText('Could not download this book.');
    }
  }

  Future<void> _downloadWithAndroidManager({required String filePath}) async {
    try {
      final sizeBytes = await _channel.invokeMethod<int>(
        'downloadPdf',
        {
          'url': downloadUrl,
          'path': filePath,
          'downloadId': widget.id,
        },
      );
      if (_cancelRequested) {
        final file = File(filePath);
        if (await file.exists()) await file.delete();
        return;
      }
      final size = formatBytes(sizeBytes ?? 0, 1);
      final book = {
        'id': widget.id,
        'path': filePath,
        'image': widget.image,
        'size': size,
        'name': widget.name,
        'originalFileName': widget.originalFileName,
        'quiz': widget.quiz,
      };

      ref.read(downloadsNotifierProvider.notifier).addBook(book, widget.id);
      if (mounted) Navigator.pop(context, size);
    } on PlatformException catch (error) {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
      if (!mounted || _cancelRequested || error.code == 'download_cancelled') {
        return;
      }
      Navigator.pop(context);
      context.showSnackBarUsingText(
        error.message ?? 'Could not download this book.',
      );
    }
  }

  Future<void> _cancelDownload() async {
    if (_cancelRequested) return;
    setState(() => _cancelRequested = true);

    _cancelToken.cancel('Download cancelled.');
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>(
          'cancelDownload',
          {'downloadId': widget.id},
        );
      } on PlatformException {
        // The task may have completed while cancellation was requested.
      }
    }

    final filePath = _filePath;
    if (filePath != null) {
      for (final failedPath in [filePath, '$filePath.part']) {
        final file = File(failedPath);
        if (await file.exists()) await file.delete();
      }
    }

    if (!mounted) return;
    Navigator.pop(context);
    context.showSnackBarUsingText('Download cancelled.');
  }

  String _resolveDownloadUrl(String value) {
    final ref = value.trim();
    if (ref.isEmpty) return '';
    if (ref.contains('/') || ref.endsWith('.pdf')) return '';
    final fileId = ref.startsWith('_')
        ? '1${ref.substring(1)}'
        : ref.startsWith('1')
            ? ref
            : '1$ref';
    final host = ['dr', 'ive.usercontent.', 'goo', 'gle.com'].join();
    return 'https://$host/download?id=$fileId&export=download&confirm=t';
  }

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_handleNativeDownloadProgress);
    createFile();
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _handleNativeDownloadProgress(MethodCall call) async {
    if (call.method != 'downloadProgress' || !mounted) return;
    final args = Map<String, dynamic>.from(call.arguments as Map);
    if (args['downloadId'] != widget.id) return;

    final receivedBytes = args['received'] as int? ?? 0;
    final totalBytes = args['total'] as int? ?? 0;
    setState(() {
      received = receivedBytes;
      total = totalBytes;
      progress = totalBytes > 0
          ? (receivedBytes / totalBytes * 100).toStringAsFixed(0)
          : '0';
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, __) => Future.value(false),
      child: CustomAlert(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text(
                'Downloading...',
                style: TextStyle(
                  fontSize: 15.0,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12.0),
              const AdaptiveAdBanner(
                placement: AdBannerPlacement.download,
              ),
              const SizedBox(height: 20.0),
              Container(
                height: 5,
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.all(
                    Radius.circular(10),
                  ),
                ),
                child: LinearProgressIndicator(
                  value: double.parse(progress) / 100.0,
                  valueColor: AlwaysStoppedAnimation(
                    context.theme.colorScheme.secondary,
                  ),
                  backgroundColor:
                      context.theme.colorScheme.secondary.withValues(
                    alpha: 0.3,
                  ),
                ),
              ),
              const SizedBox(height: 5.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    '$progress %',
                    style: const TextStyle(
                      fontSize: 13.0,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${formatBytes(received, 1)} '
                    'of ${formatBytes(total, 1)}',
                    style: const TextStyle(
                      fontSize: 13.0,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: _cancelRequested ? null : _cancelDownload,
                icon: _cancelRequested
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.close_rounded),
                label: Text(_cancelRequested ? 'Cancelling...' : 'Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
