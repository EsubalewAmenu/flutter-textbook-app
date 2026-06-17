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
    final hasValidLocalCatalog = await _isValidCatalogFile(file);
    final client = httpClient ?? _catalogHttpClient();

    if (!hasValidLocalCatalog) {
      await _downloadCatalog(file: file, httpClient: client);
      return;
    }

    try {
      if (await _hasRemoteUpdate(file: file, httpClient: client)) {
        await _downloadCatalog(file: file, httpClient: client);
      }
    } catch (_) {
      // A cached catalog is already available, so update checks stay optional.
    }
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

  static Dio _catalogHttpClient() {
    return Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 5),
      ),
    );
  }

  static Future<bool> _hasRemoteUpdate({
    required File file,
    required Dio httpClient,
  }) async {
    final remoteUpdatedAt = await _remoteLastModified(httpClient);
    if (remoteUpdatedAt == null) return false;

    final localUpdatedAt = (await file.lastModified()).toUtc();
    return !localUpdatedAt.isAtSameMomentAs(remoteUpdatedAt);
  }

  static Future<DateTime?> _remoteLastModified(Dio httpClient) async {
    final response = await httpClient.head<dynamic>(_downloadUrl);
    return _lastModifiedFromHeaders(response.headers);
  }

  static Future<void> _downloadCatalog({
    required File file,
    required Dio httpClient,
  }) async {
    final response = await httpClient.get<String>(
      _downloadUrl,
      options: Options(responseType: ResponseType.plain),
    );
    final data = response.data;
    if (data == null || data.trim().isEmpty) {
      throw const FormatException('New catalog is empty.');
    }

    final decoded = _decodeCatalog(data);
    final tempFile = File('${file.path}.download');
    await tempFile.writeAsString(data, flush: true);
    await tempFile.rename(file.path);

    final remoteUpdatedAt = _lastModifiedFromHeaders(response.headers);
    if (remoteUpdatedAt != null) {
      await file.setLastModified(remoteUpdatedAt);
    }

    _catalog = decoded;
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

  static DateTime? _lastModifiedFromHeaders(Headers headers) {
    final value = headers.value(HttpHeaders.lastModifiedHeader);
    if (value == null || value.isEmpty) return null;
    return HttpDate.parse(value).toUtc();
  }

  static Map<String, dynamic> _decodeCatalog(String raw) {
    final catalog = jsonDecode(raw) as Map<String, dynamic>;
    if (catalog['feeds'] is! Map || catalog['chapterGroups'] is! Map) {
      throw const FormatException('Downloaded catalog has invalid structure.');
    }
    return catalog;
  }
}
