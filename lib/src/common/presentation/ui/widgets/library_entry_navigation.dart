import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/features.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String libraryEntryCover(Entry entry) {
  return entry.link![0].href!;
}

String libraryEntryRoute(Entry entry) {
  return entry.link![1].href!;
}

bool isLibraryCollection(Entry entry) {
  return entry.category!.any((category) => category.label == 'Collection');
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
      title: entry.title!.t!,
      url: libraryEntryRoute(entry),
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
