import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_ebook_app/src/common/constants/strings.dart';
import 'package:flutter_ebook_app/src/common/data/data_sources/downloads/downloads_local_data_source_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sembast/sembast.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  late Directory root;
  late Database database;
  late Directory documents;
  late String savedPath;
  late String restoredPath;
  late DownloadsLocalDataSourceImpl source;
  final store = stringMapStoreFactory.store('downloads');
  var directoryRequests = 0;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('textbooks-ios-paths-');
    database = await databaseFactoryMemory.openDatabase('downloads');
    final oldContainer = Directory(path.join(root.path, 'OLD'));
    final oldDownloads =
        Directory(path.join(oldContainer.path, 'Documents', appName));
    await oldDownloads.create(recursive: true);
    savedPath = path.join(oldDownloads.path, 'chapter.pdf');
    await File(savedPath).writeAsBytes([1, 2, 3]);
    await store.record('chapter').put(database, {
      'id': 'chapter',
      'path': savedPath,
      'originalFileName': 'Original.pdf',
    });
    await oldContainer.rename(path.join(root.path, 'NEW'));
    documents = Directory(path.join(root.path, 'NEW', 'Documents'));
    restoredPath = path.join(documents.path, appName, 'chapter.pdf');
    directoryRequests = 0;
    source = DownloadsLocalDataSourceImpl(
      database: database,
      store: store,
      documentsDirectory: () async {
        directoryRequests++;
        return documents;
      },
    );
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await database.close();
    await root.delete(recursive: true);
  });

  test('iOS list, lookup and stream restore files after container relocation',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect((await source.downloadList()).single['path'], restoredPath);
    final book = (await source.fetchBook('chapter'))!;
    expect(book['path'], restoredPath);
    expect(book['originalFileName'], 'Original.pdf');
    expect(
      (await source.downloadListStream().first).single['path'],
      restoredPath,
    );
    expect(await File(book['path'] as String).readAsBytes(), [1, 2, 3]);
    expect((await store.record('chapter').get(database))!['path'], savedPath);
  });

  test('Android preserves stored paths and never queries iOS directories',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect((await source.downloadList()).single['path'], savedPath);
    expect((await source.fetchBook('chapter'))!['path'], savedPath);
    expect((await source.downloadListStream().first).single['path'], savedPath);
    expect(directoryRequests, 0);
  });

  test('iOS does not relink missing files or replace an existing valid path',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await File(restoredPath).delete();
    expect((await source.fetchBook('chapter'))!['path'], savedPath);
    await File(savedPath).parent.create(recursive: true);
    await File(savedPath).writeAsBytes([4, 5]);
    await File(restoredPath).writeAsBytes([6, 7]);
    expect((await source.fetchBook('chapter'))!['path'], savedPath);
  });
}
