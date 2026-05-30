import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/presentation/ui/screens/pdf_reader_screen.dart';

const _channel = MethodChannel('ethio_digital_library/pdf_renderer');

Future<void> openPdfForReading({
  required BuildContext context,
  required String path,
  required String title,
  bool encrypted = false,
  String originalFileName = '',
}) async {
  final pdfPath = await _preparePdfPath(
    path: path,
    encrypted: encrypted,
    originalFileName: originalFileName,
  );

  if (!context.mounted) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PdfReaderScreen(
        filePath: pdfPath,
        title: title,
      ),
    ),
  );
}

Future<String> _preparePdfPath({
  required String path,
  required bool encrypted,
  required String originalFileName,
}) async {
  if (!encrypted) return path;
  if (!Platform.isAndroid) {
    throw const FileSystemException(
      'Encrypted PDF reading is currently available on Android only.',
    );
  }

  final decryptedPath = await _channel.invokeMethod<String>(
    'decryptPdf',
    {
      'path': path,
      'originalFileName': originalFileName,
    },
  );
  if (decryptedPath == null || decryptedPath.isEmpty) {
    throw const FileSystemException('Could not prepare the PDF for reading.');
  }
  return decryptedPath;
}
