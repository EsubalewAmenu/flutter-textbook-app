import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class DownloadAlert extends ConsumerStatefulWidget {
  final String url;
  final String name;
  final String image;
  final String id;

  const DownloadAlert({
    super.key,
    required this.url,
    required this.name,
    required this.image,
    required this.id,
  });

  static Future show({
    required BuildContext context,
    required String url,
    required String name,
    required String image,
    required String id,
  }) async {
    return showDialog(
      barrierDismissible: false,
      context: context,
      builder: (context) => DownloadAlert(
        url: url,
        name: name,
        image: image,
        id: id,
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
  )..interceptors.add(LogmanDioInterceptor());
  int received = 0;
  String progress = '0';
  int total = 0;

  String get downloadUrl => _resolveDriveDownloadUrl(widget.url);

  String get fileName {
    final safeId = widget.id.replaceAll(RegExp('[^a-zA-Z0-9_-]+'), '_');
    final safeName = widget.name
        .replaceAll(RegExp('[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp('_+'), '_')
        .replaceAll(RegExp('^_|_\$'), '');
    return '${safeId}_$safeName';
  }

  Future<void> checkPermissionAndDownload() async {
    if (kIsWeb || Platform.isMacOS) {
      createFile();
      return;
    }

    final PermissionStatus permission = await Permission.storage.status;

    if (permission != PermissionStatus.granted) {
      await Permission.storage.request();
      // access media location needed for android 10/Q
      await Permission.accessMediaLocation.request();
      // manage external storage needed for android 11/R
      await Permission.manageExternalStorage.request();
      createFile();
    } else {
      createFile();
    }
  }

  Future<void> createFile() async {
    final appDocDir = Platform.isAndroid
        ? await getExternalStorageDirectory()
        : await getApplicationDocumentsDirectory();

    final String dirPath = path.join(appDocDir!.path, appName);
    Directory(dirPath).createSync(recursive: true);
    final String filePath = path.join(dirPath, '$fileName.pdf');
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
    if (widget.url.startsWith('asset://')) {
      await _copyAsset(filePath: filePath);
      return;
    }

    if (downloadUrl.isEmpty) {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
      if (!mounted) return;
      Navigator.pop(context);
      context.showSnackBarUsingText(
        'Drive file ID is not configured for this book.',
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
          };

          ref.read(downloadsNotifierProvider.notifier).addBook(book, widget.id);
          if (mounted) Navigator.pop(context, size);
        }
      }
    } on DioException {
      for (final failedPath in [filePath, tempPath]) {
        final file = File(failedPath);
        if (await file.exists()) {
          await file.delete();
        }
      }
      if (!mounted) return;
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
      final size = formatBytes(sizeBytes ?? 0, 1);
      final book = {
        'id': widget.id,
        'path': filePath,
        'image': widget.image,
        'size': size,
        'name': widget.name,
      };

      ref.read(downloadsNotifierProvider.notifier).addBook(book, widget.id);
      if (mounted) Navigator.pop(context, size);
    } on PlatformException catch (error) {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
      if (!mounted) return;
      Navigator.pop(context);
      context.showSnackBarUsingText(
        error.message ?? 'Could not download this book.',
      );
    }
  }

  Future<void> _copyAsset({required String filePath}) async {
    final assetPath = widget.url.replaceFirst('asset://', '');
    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List();
    await File(filePath).writeAsBytes(bytes, flush: true);

    setState(() {
      received = bytes.length;
      total = bytes.length;
      progress = '100';
    });

    final size = formatBytes(bytes.length, 1);
    final book = {
      'id': widget.id,
      'path': filePath,
      'image': widget.image,
      'size': size,
      'name': widget.name,
    };

    ref.read(downloadsNotifierProvider.notifier).addBook(book, widget.id);
    if (mounted) Navigator.pop(context, size);
  }

  String _resolveDriveDownloadUrl(String value) {
    final ref = value.trim();
    if (ref.isEmpty) return '';
    if (ref.startsWith('asset://')) return ref;
    if (ref.startsWith('https://drive.usercontent.google.com') ||
        ref.startsWith('https://drive.google.com')) {
      return ref;
    }
    if (ref.startsWith('http://') || ref.startsWith('https://')) {
      return ref;
    }
    if (ref.contains('/') || ref.endsWith('.pdf')) return '';
    return 'https://drive.usercontent.google.com/u/0/uc?id=$ref&export=download';
  }

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_handleNativeDownloadProgress);
    checkPermissionAndDownload();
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
      onPopInvoked: (_) => Future.value(false),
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
                      context.theme.colorScheme.secondary.withOpacity(0.3),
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
            ],
          ),
        ),
      ),
    );
  }
}
