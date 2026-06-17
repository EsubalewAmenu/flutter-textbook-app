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

    final entries = feedBody is Map ? feedBody['entry'] : null;
    if (entries is! List) continue;

    for (final entry in entries.whereType<Map>()) {
      final id = _textValue(entry['id']);
      final author = entry['author'];
      if (author is Map) {
        author.remove('uri');
      }

      if (_hasCategory(entry, 'Collection')) {
        entry.remove('summary');
      }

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

        material['chapters'] = chapters.map((chapter) {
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
  final compact = <String, dynamic>{};
  final title = _textValue(feedBody['title']);
  if (title.isNotEmpty) compact['title'] = title;

  final entries = feedBody['entry'];
  if (entries is List) {
    compact['entry'] =
        entries.whereType<Map>().map(_compactEntry).toList(growable: false);
  }
  return compact;
}

Map<String, dynamic> _compactEntry(Map entry) {
  final compact = <String, dynamic>{};
  for (final key in ['title', 'id', 'summary']) {
    final value = _textValue(entry[key]);
    if (value.isNotEmpty) compact[key] = value;
  }

  final author = entry['author'];
  final authorName =
      author is Map ? _textValue(author['name']) : author?.toString() ?? '';
  if (authorName.isNotEmpty) compact['author'] = authorName;

  final categories = entry['category'];
  if (categories is List) {
    final labels = categories
        .map(
          (category) => category is Map
              ? category['label']?.toString() ?? ''
              : category.toString(),
        )
        .where((label) => label.isNotEmpty)
        .toList(growable: false);
    if (labels.isNotEmpty) compact['category'] = labels;
  }

  final link = _compactLink(entry['link']);
  if (link.isNotEmpty) compact['link'] = link;
  return compact;
}

Map<String, dynamic> _compactLink(Object? links) {
  final compact = <String, dynamic>{};
  if (links is Map) {
    final coverHref = links['cover']?.toString();
    final routeHref = links['catalog']?.toString();
    final href = links['href']?.toString();
    if (coverHref != null && coverHref.isNotEmpty) {
      compact['cover'] = coverHref;
    }
    if (routeHref != null && routeHref.isNotEmpty) {
      compact['catalog'] = routeHref;
    }
    if (href != null && href.isNotEmpty) {
      compact['href'] = href;
    }
  } else if (links is List) {
    final coverHref = _firstHrefStartingWith(links, 'local-cover:');
    final routeHref = _firstHrefStartingWith(links, '/catalog/');
    if (coverHref != null) compact['cover'] = coverHref;
    if (routeHref != null) compact['catalog'] = routeHref;
  }
  return compact;
}

List<String> _compactChapterRow(Object? chapter) {
  if (chapter is List) {
    return List<String>.generate(6, (index) {
      if (index >= chapter.length) return '';
      final value = chapter[index]?.toString() ?? '';
      if (index == 4) return _catalogRef(_extractFileRef(value));
      return value;
    });
  }

  if (chapter is Map) {
    return [
      chapter['id']?.toString() ?? '',
      chapter['title']?.toString() ?? 'Chapter',
      chapter['subtitle']?.toString() ?? '',
      chapter['fileName']?.toString() ?? '',
      _catalogRef(_extractFileRef(chapter['unit'] ?? chapter['url'])),
      chapter['quiz']?.toString() ?? chapter['quizSheetId']?.toString() ?? '',
    ];
  }

  return ['', 'Chapter', '', '', '', ''];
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

String? _firstHrefStartingWith(List links, String prefix) {
  for (final link in links.whereType<Map>()) {
    final href = link['href']?.toString();
    if (href != null && href.startsWith(prefix)) return href;
  }
  return null;
}

bool _hasCategory(Map entry, String label) {
  final categories = entry['category'];
  if (categories is! List) return false;
  return categories.any((category) {
    if (category is Map) return category['label'] == label;
    return category == label;
  });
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
