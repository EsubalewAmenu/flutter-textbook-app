import 'dart:convert';
import 'dart:io';

final _catalogFile = File('assets/data/local_catalog.json');
final _fileRefPattern = RegExp(r'^[A-Za-z0-9_-]{20,}$');

void main() {
  final catalog =
      jsonDecode(_catalogFile.readAsStringSync()) as Map<String, dynamic>;
  final result = _cleanCatalog(catalog);

  const encoder = JsonEncoder.withIndent('  ');
  _catalogFile.writeAsStringSync('${encoder.convert(result.catalog)}\n');

  stdout.writeln(
    'Cleaned local catalog: ${result.feedCount} feeds, '
    '${result.bookCount} books, '
    '${result.groupCount} chapter groups, '
    '${result.configuredChapterCount}/${result.chapterCount} chapters configured.',
  );
}

_CatalogResult _cleanCatalog(Map<String, dynamic> catalog) {
  final feeds = (catalog['feeds'] as Map?)?.cast<String, dynamic>() ?? {};
  final chapterGroups =
      (catalog['chapterGroups'] as Map?)?.cast<String, dynamic>() ?? {};

  var bookCount = 0;
  var chapterCount = 0;
  var configuredChapterCount = 0;

  for (final feed in feeds.values.whereType<Map>()) {
    feed.remove('version');
    feed.remove('encoding');

    final feedBody = feed['feed'];
    if (feedBody is Map) {
      feedBody.remove('link');
    }

    final entries = feedBody is Map ? feedBody['entries'] : null;
    if (entries is! List) continue;

    for (final entry in entries.whereType<List>()) {
      final id = entry[1].toString();
      if (id.startsWith('pdf-')) bookCount += 1;
    }

    feed['feed'] = _compactFeed(feedBody as Map);
  }

  for (final tabs in chapterGroups.values.whereType<List>()) {
    for (final tab in tabs.whereType<Map>()) {
      final materials = tab['materials'];
      if (materials is! List) continue;

      for (final material in materials.whereType<Map>()) {
        material
          ..remove('id')
          ..remove('subtitle')
          ..remove('url')
          ..remove('cover');

        final chapters = material['chapters'];
        if (chapters is! List) continue;

        material['chapters'] = chapters.cast<List>().map((chapter) {
          chapterCount += 1;
          final row = _compactChapterRow(chapter);
          if (row[4].isNotEmpty) {
            configuredChapterCount += 1;
          }
          return row;
        }).toList(growable: false);
      }
    }
  }

  return _CatalogResult(
    catalog: {
      'feeds': feeds,
      'chapterGroups': chapterGroups,
    },
    feedCount: feeds.length,
    groupCount: chapterGroups.length,
    bookCount: bookCount,
    chapterCount: chapterCount,
    configuredChapterCount: configuredChapterCount,
  );
}

Map<String, dynamic> _compactFeed(Map feedBody) {
  final entries = feedBody['entries'];
  return {
    'title': _textValue(feedBody['title']),
    'entries': entries is List
        ? entries.cast<List>().map(_compactEntryRow).toList(growable: false)
        : const <List<Object>>[],
  };
}

List<Object> _compactEntryRow(List row) {
  final id = row[1].toString();
  final categories = _completeCategoryLabels(id, _categoryLabels(row[3]));
  return List<Object>.generate(7, (index) {
    if (index == 3) return categories;
    if (index >= row.length) return '';
    return row[index]?.toString() ?? '';
  });
}

List<String> _categoryLabels(Object? categories) {
  if (categories == null) return const <String>[];
  final values = categories is List ? categories : [categories];
  return values
      .map((category) {
        if (category is Map) return category['label']?.toString() ?? '';
        return category.toString();
      })
      .where((label) => label.isNotEmpty)
      .toList(growable: false);
}

List<String> _completeCategoryLabels(String id, List<String> labels) {
  final completed = labels.toSet();
  if (id.startsWith('collection-')) completed.add('Collection');
  if (id.startsWith('pdf-')) completed.add('PDF');
  return completed.toList(growable: false);
}

List<String> _compactChapterRow(List row) {
  return List<String>.generate(6, (index) {
    if (index >= row.length) return '';
    final value = row[index]?.toString() ?? '';
    if (index == 4) return _catalogRef(_extractFileRef(value));
    return value;
  });
}

String _catalogRef(String value) {
  if (!value.startsWith('1')) return value;
  final hidden = value.substring(1);
  if (hidden.startsWith('1')) return '_$hidden';
  return hidden;
}

String _extractFileRef(Object? value) {
  final ref = value?.toString().trim() ?? '';
  if (ref.isEmpty) return '';
  if (_fileRefPattern.hasMatch(ref)) return ref;

  final uri = Uri.tryParse(ref);
  if (uri == null || !uri.hasScheme) {
    throw FormatException('Invalid chapter file reference: $ref');
  }

  final webHost = ['dr', 'ive.', 'goo', 'gle.com'].join();
  final contentHost = ['dr', 'ive.usercontent.', 'goo', 'gle.com'].join();
  if (!uri.host.contains(webHost) && !uri.host.contains(contentHost)) {
    throw FormatException('Only configured file references are allowed: $ref');
  }

  final queryId = uri.queryParameters['id'];
  if (queryId != null && _fileRefPattern.hasMatch(queryId)) return queryId;

  final match = RegExp('/file/d/([^/]+)').firstMatch(uri.path);
  final pathId = match?.group(1);
  if (pathId != null && _fileRefPattern.hasMatch(pathId)) return pathId;

  throw FormatException('Could not extract file reference from: $ref');
}

String _textValue(Object? value) {
  if (value is Map) return value[r'$t']?.toString() ?? '';
  return value?.toString() ?? '';
}

class _CatalogResult {
  final Map<String, dynamic> catalog;
  final int feedCount;
  final int groupCount;
  final int bookCount;
  final int chapterCount;
  final int configuredChapterCount;

  const _CatalogResult({
    required this.catalog,
    required this.feedCount,
    required this.groupCount,
    required this.bookCount,
    required this.chapterCount,
    required this.configuredChapterCount,
  });
}
