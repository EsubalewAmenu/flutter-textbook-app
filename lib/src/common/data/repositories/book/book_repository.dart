import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:xml2json/xml2json.dart';

typedef BookRepositoryData = ({CategoryFeed? feed, HttpFailure? failure});

abstract class BookRepository {
  final Dio httpClient;

  const BookRepository(this.httpClient);

  Future<BookRepositoryData> getCategory(String url) async {
    final localFeed = await LocalCatalog.feedFor(url);
    if (localFeed != null) {
      return (feed: localFeed, failure: null);
    }

    try {
      final res = await httpClient.get(url);
      CategoryFeed category;
      final Xml2Json xml2json = Xml2Json();
      xml2json.parse(res.data.toString());
      final json = jsonDecode(xml2json.toGData());
      category = CategoryFeed.fromJson(json as Map<String, dynamic>);
      return (feed: category, failure: null);
    } on DioException catch (error) {
      final statusCode = error.response?.statusCode ?? 500;
      if (statusCode == 404) {
        return (feed: null, failure: HttpFailure.notFound);
      }
      return (feed: null, failure: HttpFailure.unknown);
    }
  }
}

mixin LocalCatalog {
  static Map<String, dynamic>? _feeds;

  static Future<CategoryFeed?> feedFor(String url) async {
    final feeds = await _loadFeeds();
    final key = _normalizeUrl(url);
    final feedJson = feeds[key];
    if (feedJson == null) return null;
    return CategoryFeed.fromJson(feedJson as Map<String, dynamic>);
  }

  static Future<Map<String, dynamic>> _loadFeeds() async {
    final cached = _feeds;
    if (cached != null) return cached;

    final raw = await rootBundle.loadString('assets/data/local_catalog.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final feeds = json['feeds'] as Map<String, dynamic>;
    _feeds = feeds;
    return feeds;
  }

  static String _normalizeUrl(String url) {
    var normalized = url.replaceAll(baseURL, '');
    normalized = normalized.replaceAll(RegExp(r'([?&])page=\d+'), '');
    normalized = normalized.replaceAll('?&', '?');
    if (normalized.endsWith('?') || normalized.endsWith('&')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }
}
