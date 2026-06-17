import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/presentation/ui/screens/pdf_reader_screen.dart';

const _channel = MethodChannel('ethio_digital_library/pdf_renderer');

Future<void> openPdfForReading({
  required BuildContext context,
  required String path,
  required String title,
  String originalFileName = '',
  String? quizChapterId,
}) async {
  final pdfPath = await _preparePdfPath(
    path: path,
    originalFileName: originalFileName,
  );

  if (!context.mounted) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PdfReaderScreen(
        filePath: pdfPath,
        title: title,
        storageKey: originalFileName.isNotEmpty ? originalFileName : title,
        quizChapterId: quizChapterId,
      ),
    ),
  );
}

Future<String> _preparePdfPath({
  required String path,
  required String originalFileName,
}) async {
  if (!Platform.isAndroid) {
    throw const FileSystemException(
      'This reader is currently available on Android only.',
    );
  }

  final readerPath = await _channel.invokeMethod<String>(
    'preparePdf',
    {
      'path': path,
      'originalFileName': originalFileName,
    },
  );
  if (readerPath == null || readerPath.isEmpty) {
    throw const FileSystemException('Could not prepare the PDF for reading.');
  }
  return readerPath;
}
