import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast.dart';

class DownloadsLocalDataSourceImpl implements DownloadsLocalDataSource {
  final Database _database;
  final StoreRef<String, Map<String, dynamic>> _store;
  final Future<Directory> Function() _documentsDirectory;

  const DownloadsLocalDataSourceImpl({
    required Database database,
    required StoreRef<String, Map<String, dynamic>> store,
    Future<Directory> Function() documentsDirectory =
        getApplicationDocumentsDirectory,
  })  : _database = database,
        _store = store,
        _documentsDirectory = documentsDirectory;

  bool get _restoreIosPaths =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<List<Map<String, dynamic>>> _restorePaths(
    List<Map<String, dynamic>> books,
  ) async {
    if (!_restoreIosPaths || books.isEmpty) return books;
    final documents = await _documentsDirectory();
    return Future.wait(
      books.map((book) async {
        final savedPath = book['path'];
        if (savedPath is! String || await File(savedPath).exists()) return book;
        // iOS can change the data-container UUID during an app update or restore.
        final currentPath = path.join(
          documents.path,
          appName,
          path.basename(savedPath),
        );
        if (!await File(currentPath).exists()) return book;
        return {...book, 'path': currentPath};
      }),
    );
  }

  @override
  Future<void> addBook(Map<String, dynamic> book, String id) async {
    await _store.record(id).put(_database, book, merge: true);
  }

  @override
  Future<void> clearBooks() async {
    await _store.delete(_database);
  }

  @override
  Future<void> deleteAllBooksWithId(String id) async {
    await _store.record(id).delete(_database);
  }

  @override
  Future<void> deleteBook(String id) async {
    await _store.record(id).delete(_database);
  }

  @override
  Future<List<Map<String, dynamic>>> downloadList() async {
    final records = await _store.query().getSnapshots(_database);
    return _restorePaths(records.map((record) => record.value).toList());
  }

  @override
  Future<Map<String, dynamic>?> fetchBook(String id) async {
    final book = await _store.record(id).get(_database);
    if (book == null) return null;
    return (await _restorePaths([book])).single;
  }

  @override
  Stream<List<Map<String, dynamic>>> downloadListStream() {
    final books =
        _store.query().onSnapshots(_database).map<List<Map<String, dynamic>>>(
              (records) => records
                  .map<Map<String, dynamic>>((record) => record.value)
                  .toList(),
            );
    return _restoreIosPaths ? books.asyncMap(_restorePaths) : books;
  }
}

final downloadsLocalDataSourceProvider =
    Provider.autoDispose<DownloadsLocalDataSource>(
  (ref) {
    final database = ref.watch(downloadsDatabaseProvider);
    final store = ref.watch(storeRefProvider);
    return DownloadsLocalDataSourceImpl(database: database, store: store);
  },
);
