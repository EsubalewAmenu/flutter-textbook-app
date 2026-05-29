import 'dart:convert';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_icons/flutter_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

@RoutePage()
class BookDetailsScreen extends ConsumerStatefulWidget {
  final Entry entry;
  final String imgTag;
  final String titleTag;
  final String authorTag;

  const BookDetailsScreen({
    super.key,
    required this.entry,
    required this.imgTag,
    required this.titleTag,
    required this.authorTag,
  });

  @override
  ConsumerState<BookDetailsScreen> createState() => _BookDetailsScreenState();
}

class _BookDetailsScreenState extends ConsumerState<BookDetailsScreen> {
  @override
  Widget build(BuildContext context) {
    final autoRouteTopRoute = context.watchRouter.currentChild;
    final canPop = context.router.canPop();

    return Scaffold(
      appBar: AppBar(
        leading: !canPop && autoRouteTopRoute?.name == 'BookDetailsRoute'
            ? CloseButton(
                onPressed: () {
                  Navigator.pop(context);
                },
              )
            : null,
        backgroundColor: context.isSmallScreen ? null : Colors.transparent,
        actions: <Widget>[
          ref.watch(favoritesNotifierProvider).maybeWhen(
                orElse: () => const SizedBox.shrink(),
                data: (favorites) {
                  final favorited = favorites.indexWhere(
                        (element) => element.id!.t == widget.entry.id!.t,
                      ) !=
                      -1;
                  return IconButton(
                    onPressed: () async {
                      if (favorited) {
                        ref
                            .watch(favoritesNotifierProvider.notifier)
                            .deleteBook(widget.entry.id!.t ?? '');
                      } else {
                        ref
                            .watch(favoritesNotifierProvider.notifier)
                            .addBook(widget.entry, widget.entry.id!.t ?? '');
                      }
                    },
                    icon: Icon(
                      favorited ? Icons.favorite : Feather.heart,
                      color: favorited
                          ? Colors.red
                          : context.theme.iconTheme.color,
                    ),
                  );
                },
              ),
          IconButton(
            onPressed: () => _share(),
            icon: const Icon(Feather.share),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        children: [
          const SizedBox(height: 10.0),
          _BookDescriptionSection(
            entry: widget.entry,
            authorTag: widget.authorTag,
            imgTag: widget.imgTag,
            titleTag: widget.titleTag,
          ),
          const SizedBox(height: 30.0),
          const _SectionTitle(title: 'Description'),
          const _Divider(),
          const SizedBox(height: 10.0),
          DescriptionTextWidget(text: '${widget.entry.summary!.t}'),
          const SizedBox(height: 22.0),
          _ChapterDownloadsSection(entry: widget.entry),
          const SizedBox(height: 30.0),
        ],
      ),
    );
  }

  void _share() {
    SharePlus.instance.share(
      ShareParams(
        text: '${widget.entry.title!.t} by ${widget.entry.author!.name!.t}'
            'Read/Download ${widget.entry.title!.t} from ${widget.entry.link![3].href}.',
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Divider(color: context.theme.textTheme.bodySmall!.color);
  }
}

class _BookDescriptionSection extends StatelessWidget {
  final Entry entry;
  final String imgTag;
  final String titleTag;
  final String authorTag;

  const _BookDescriptionSection({
    required this.entry,
    required this.imgTag,
    required this.titleTag,
    required this.authorTag,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Hero(
          tag: imgTag,
          child: BookCover(
            source: '${entry.link![1].href}',
            title: entry.title?.t ?? '',
            author: entry.author?.name?.t,
            height: 200.0,
            width: 130.0,
          ),
        ),
        const SizedBox(width: 20.0),
        Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 5.0),
              Hero(
                tag: titleTag,
                child: Material(
                  type: MaterialType.transparency,
                  child: Text(
                    entry.title!.t!.replaceAll(r'\', ''),
                    style: const TextStyle(
                      fontSize: 20.0,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 3,
                  ),
                ),
              ),
              const SizedBox(height: 5.0),
              Hero(
                tag: authorTag,
                child: Material(
                  type: MaterialType.transparency,
                  child: Text(
                    '${entry.author!.name!.t}',
                    style: const TextStyle(
                      fontSize: 16.0,
                      fontWeight: FontWeight.w800,
                      color: Colors.grey,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5.0),
              _CategoryChips(entry: entry),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryChips extends StatelessWidget {
  final Entry entry;

  const _CategoryChips({required this.entry});

  @override
  Widget build(BuildContext context) {
    if (entry.category == null) {
      return const SizedBox.shrink();
    } else {
      return Wrap(
        children: [
          ...entry.category!.where((category) => category.label != 'PDF').map((
            category,
          ) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(0.0, 5.0, 5.0, 5.0),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  border: Border.all(
                    color: context.theme.colorScheme.secondary,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7.0,
                    vertical: 5,
                  ),
                  child: Text(
                    '${category.label}',
                    style: TextStyle(
                      color: context.theme.colorScheme.secondary,
                      fontSize: 12.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      );
    }
  }
}

class _ChapterDownloadsSection extends StatefulWidget {
  final Entry entry;

  const _ChapterDownloadsSection({required this.entry});

  @override
  State<_ChapterDownloadsSection> createState() =>
      _ChapterDownloadsSectionState();
}

class _ChapterDownloadsSectionState extends State<_ChapterDownloadsSection> {
  late final Future<List<_ChapterTab>> _tabs = _loadTabs(widget.entry);
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_ChapterTab>>(
      future: _tabs,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LoadingWidget();
        }

        final tabs = snapshot.data ?? _fallbackTabs(widget.entry);
        final selectedTab = tabs[_selectedIndex.clamp(0, tabs.length - 1)];
        final accentColor = context.theme.colorScheme.secondary;
        final textColor = context.theme.textTheme.bodyMedium?.color;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var index = 0; index < tabs.length; index++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ChoiceChip(
                        label: Text(
                          tabs[index].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        selected: _selectedIndex == index,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          color: _selectedIndex == index
                              ? Colors.white
                              : accentColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.0,
                        ),
                        backgroundColor: Colors.transparent,
                        selectedColor: accentColor,
                        disabledColor: Colors.transparent,
                        side: BorderSide(color: accentColor),
                        shape: const StadiumBorder(),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        elevation: _selectedIndex == index ? 2 : 0,
                        shadowColor: accentColor.withValues(alpha: 0.35),
                        onSelected: (_) {
                          setState(() => _selectedIndex = index);
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            for (final material in selectedTab.materials)
              _ChapterMaterialSection(
                entry: widget.entry,
                material: material,
                defaultColor: textColor,
              ),
          ],
        );
      },
    );
  }
}

class _ChapterMaterialSection extends StatelessWidget {
  final Entry entry;
  final _ChapterMaterial material;
  final Color? defaultColor;

  const _ChapterMaterialSection({
    required this.entry,
    required this.material,
    required this.defaultColor,
  });

  @override
  Widget build(BuildContext context) {
    final showTitle = material.title != entry.title?.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Padding(
            padding: const EdgeInsets.only(top: 8.0, bottom: 2.0),
            child: Text(
              material.title,
              style: TextStyle(
                color: defaultColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        for (final chapter in material.chapters)
          _ChapterDownloadTile(entry: entry, chapter: chapter),
      ],
    );
  }
}

class _ChapterDownloadTile extends ConsumerWidget {
  final Entry entry;
  final _BookChapter chapter;

  const _ChapterDownloadTile({
    required this.entry,
    required this.chapter,
  });

  String get id => chapter.id;
  String get title => '${entry.title!.t} - ${chapter.title}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(downloadsNotifierProvider).maybeWhen(
      orElse: () {
        return _downloadButton(context);
      },
      data: (books) {
        final bookIsDownloaded =
            books.indexWhere((element) => element['id'] == id) != -1;
        if (!bookIsDownloaded) {
          return _downloadButton(context);
        }
        final book = books.firstWhere((element) => element['id'] == id);
        return _chapterTile(
          context: context,
          label: 'Read',
          icon: Icons.menu_book_rounded,
          onPressed: () => openBook(book['path'] as String, context, ref),
        );
      },
    );
  }

  Widget _downloadButton(BuildContext context) => _chapterTile(
        context: context,
        label: 'Download',
        icon: Icons.file_download_outlined,
        onPressed: () {
          DownloadAlert.show(
            context: context,
            url: chapter.url,
            name: title,
            image: '${entry.link![1].href}',
            id: id,
          );
        },
      );

  Widget _chapterTile({
    required BuildContext context,
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: context.theme.textTheme.bodySmall!.color!
                .withValues(alpha: 0.25),
          ),
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          title: Text(
            chapter.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(chapter.subtitle),
          trailing: TextButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label.toUpperCase()),
          ),
        ),
      ),
    );
  }

  Future<void> openBook(
    String path,
    BuildContext context,
    WidgetRef ref,
  ) async {
    final bookFile = File(path);
    if (bookFile.existsSync()) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) {
            return PdfReaderScreen(
              filePath: path,
              title: title,
            );
          },
        ),
      );
    } else {
      context.showSnackBarUsingText(
        'Could not find the book file. Please download it again.',
      );
      ref.read(downloadsNotifierProvider.notifier).deleteBook(id);
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: context.theme.colorScheme.secondary,
        fontSize: 20.0,
        fontWeight: FontWeight.bold,
      ),
    );
  }
}

class _BookChapter {
  final String id;
  final String title;
  final String subtitle;
  final String url;

  const _BookChapter({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.url,
  });
}

class _ChapterTab {
  final String title;
  final List<_ChapterMaterial> materials;

  const _ChapterTab({
    required this.title,
    required this.materials,
  });
}

class _ChapterMaterial {
  final String id;
  final String title;
  final List<_BookChapter> chapters;

  const _ChapterMaterial({
    required this.id,
    required this.title,
    required this.chapters,
  });
}

Future<List<_ChapterTab>> _loadTabs(Entry entry) async {
  final raw = await rootBundle.loadString('assets/data/local_catalog.json');
  final json = jsonDecode(raw) as Map<String, dynamic>;
  final groups = json['chapterGroups'] as Map<String, dynamic>?;
  final group = groups?[entry.id?.t] as List<dynamic>?;
  if (group == null || group.isEmpty) {
    return _fallbackTabs(entry);
  }

  return group.map((tabJson) {
    final tab = tabJson as Map<String, dynamic>;
    final materialsJson = tab['materials'] as List<dynamic>? ?? [];
    return _ChapterTab(
      title: tab['title'] as String? ?? 'Book',
      materials: materialsJson.map((materialJson) {
        final material = materialJson as Map<String, dynamic>;
        return _ChapterMaterial(
          id: material['id'] as String? ?? entry.id!.t!,
          title: material['title'] as String? ?? entry.title!.t!,
          chapters: _chaptersFromJson(
            material['chapters'] as List<dynamic>?,
            material['id'] as String? ?? entry.id!.t!,
            material['title'] as String? ?? entry.title!.t!,
            material['url'] as String? ?? entry.link![3].href!,
          ),
        );
      }).toList(),
    );
  }).toList();
}

List<_BookChapter> _chaptersFromJson(
  List<dynamic>? chaptersJson,
  String materialId,
  String materialTitle,
  String materialUrl,
) {
  if (chaptersJson == null || chaptersJson.isEmpty) {
    return _fallbackChapters(materialId, materialTitle, materialUrl);
  }

  return chaptersJson.map((chapterJson) {
    final chapter = chapterJson as Map<String, dynamic>;
    return _BookChapter(
      id: chapter['id'] as String? ?? materialId,
      title: chapter['title'] as String? ?? 'Chapter',
      subtitle: chapter['subtitle'] as String? ?? materialTitle,
      url: chapter['url'] as String? ?? materialUrl,
    );
  }).toList();
}

List<_BookChapter> _fallbackChapters(
  String materialId,
  String materialTitle,
  String url,
) {
  final count = materialTitle.contains('Civics') ? 8 : 6;
  return List.generate(
    count,
    (index) {
      final number = index + 1;
      return _BookChapter(
        id: '$materialId-chapter-$number',
        title: 'Chapter $number',
        subtitle: '$materialTitle chapter $number',
        url: url,
      );
    },
  );
}

List<_ChapterTab> _fallbackTabs(Entry entry) {
  final title = entry.title!.t ?? 'Book';
  return [
    _ChapterTab(
      title: 'Book',
      materials: [
        _ChapterMaterial(
          id: entry.id!.t!,
          title: title,
          chapters: _fallbackChapters(
            entry.id!.t!,
            title,
            entry.link![3].href!,
          ),
        ),
      ],
    ),
  ];
}
