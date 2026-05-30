import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/features.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String libraryEntryCover(Entry entry) {
  final links = entry.link ?? [];
  for (final link in links) {
    final href = link.href;
    if (href != null && href.startsWith('local-cover:')) return href;
  }
  final fallback = links.length > 1 ? links[1].href : null;
  if (fallback != null && fallback.trim().isNotEmpty) return fallback;
  return 'local-cover:place';
}

String? libraryEntryRoute(Entry entry) {
  final links = entry.link ?? [];
  for (final link in links) {
    final href = link.href;
    if (href != null && href.startsWith('/catalog/')) return href;
  }
  return links.length > 3 ? links[3].href : null;
}

bool isLibraryCollection(Entry entry) {
  final categories = entry.category ?? [];
  if (categories.any((category) => category.label == 'Collection')) {
    return true;
  }

  final href = libraryEntryRoute(entry);
  return href?.startsWith('/catalog/') == true ||
      href?.startsWith('/publicdomain/') == true;
}

void openLibraryEntry({
  required BuildContext context,
  required WidgetRef ref,
  required Entry entry,
  required String imgTag,
  required String titleTag,
  required String authorTag,
}) {
  final isLibraryTab = ref.read(currentTabNotifierProvider).isLibraryTab;

  if (isLibraryCollection(entry)) {
    final route = GenreRoute(
      title: entry.title?.t ?? 'Digital Library',
      url: libraryEntryRoute(entry)!,
    );
    if (context.isLargeScreen && isLibraryTab) {
      context.router.replace(route);
    } else {
      context.router.push(route);
    }
    return;
  }

  final route = BookDetailsRoute(
    entry: entry,
    imgTag: imgTag,
    titleTag: titleTag,
    authorTag: authorTag,
  );

  if (context.isLargeScreen && isLibraryTab) {
    context.router.replace(route);
  } else {
    context.router.push(route);
  }
}
