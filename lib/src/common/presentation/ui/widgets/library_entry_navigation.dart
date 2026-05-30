import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/features.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

bool isLibraryCollection(Entry entry) {
  final categories = entry.category ?? [];
  if (categories.any((category) => category.label == 'Collection')) {
    return true;
  }

  final links = entry.link;
  if (links == null || links.length < 4) return false;
  final href = links[3].href;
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
      url: entry.link![3].href!,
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
