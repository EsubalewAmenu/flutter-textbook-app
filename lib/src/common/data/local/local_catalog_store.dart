// ignore_for_file: avoid_classes_with_only_static_members

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

class LocalCatalogStore {
  static const String _driveFileId = '12OUPAkrY02AINdFaIFTQkE2EBUZRvS5h';
  static const String _fileName = 'local_catalog.json';
  static const String _downloadUrl =
      'https://drive.google.com/uc?export=download&id=$_driveFileId';

  static Map<String, dynamic>? _catalog;

  static Future<void> ensureCatalogDownloaded({Dio? httpClient}) async {
    final file = await _catalogFile();
    if (await _isValidCatalogFile(file)) return;

    final client = httpClient ?? Dio();
    final response = await client.get<String>(
      _downloadUrl,
      options: Options(responseType: ResponseType.plain),
    );
    final data = response.data;
    if (data == null || data.trim().isEmpty) {
      throw const FormatException('Downloaded catalog is empty.');
    }

    final decoded = _decodeCatalog(data);
    final tempFile = File('${file.path}.download');
    await tempFile.writeAsString(data, flush: true);
    await tempFile.rename(file.path);
    _catalog = decoded;
  }

  static Future<Map<String, dynamic>> readCatalog() async {
    final cached = _catalog;
    if (cached != null) return cached;

    final file = await _catalogFile();
    if (!await file.exists()) {
      throw StateError('Local catalog has not been downloaded.');
    }

    final catalog = _decodeCatalog(await file.readAsString());
    _catalog = catalog;
    return catalog;
  }

  static Future<File> _catalogFile() async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/$_fileName');
  }

  static Future<bool> _isValidCatalogFile(File file) async {
    if (!await file.exists()) return false;
    try {
      _catalog = _decodeCatalog(await file.readAsString());
      return true;
    } catch (_) {
      await file.delete();
      _catalog = null;
      return false;
    }
  }

  static Map<String, dynamic> _decodeCatalog(String raw) {
    final catalog = jsonDecode(raw) as Map<String, dynamic>;
    if (catalog['feeds'] is! Map || catalog['chapterGroups'] is! Map) {
      throw const FormatException('Downloaded catalog has invalid structure.');
    }
    return catalog;
  }
}
