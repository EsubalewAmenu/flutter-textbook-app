import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/features.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@RoutePage()
class GenreScreen extends ConsumerStatefulWidget {
  final String title;
  final String url;

  const GenreScreen({
    super.key,
    required this.title,
    required this.url,
  });

  @override
  ConsumerState<GenreScreen> createState() => _GenreScreenState();
}

class _GenreScreenState extends ConsumerState<GenreScreen> {
  final _scrollController = ScrollController();
  int page = 1;

  @override
  void initState() {
    super.initState();
    _fetch();
    _scrollController.addListener(paginationListener);
  }

  void _fetch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(genreFeedNotifierProvider(widget.url).notifier).fetch();
    });
  }

  @override
  void didUpdateWidget(covariant GenreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      page = 1;
      _fetch();
    }
  }

  void paginationListener() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 250) {
      ref.read(genreFeedNotifierProvider(widget.url)).maybeWhen(
        data: (data) {
          final loadingMore = data.loadingMore;
          if (!loadingMore) {
            page += 1;
            ref
                .read(genreFeedNotifierProvider(widget.url).notifier)
                .paginate(page);
          }
        },
        orElse: () {
          return;
        },
      );
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(paginationListener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final autoRouteTopRoute = context.watchRouter.currentChild;
    final canPop = context.router.canPop();

    return Scaffold(
      appBar: AppBar(
        leading: !canPop && autoRouteTopRoute?.name == 'GenreRoute'
            ? CloseButton(
                onPressed: () {
                  Navigator.pop(context);
                },
              )
            : null,
        backgroundColor: context.isSmallScreen ? null : Colors.transparent,
        centerTitle: true,
        title: Text(widget.title),
      ),
      body: Column(
        children: [
          const AdaptiveAdBanner(placement: AdBannerPlacement.gradeBooks),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 500),
              child: ref.watch(genreFeedNotifierProvider(widget.url)).maybeWhen(
                    orElse: () => const SizedBox.shrink(),
                    loading: () => const LoadingWidget(),
                    data: (data) {
                      final books = data.books;
                      final loadingMore = data.loadingMore;
                      return ListView(
                        controller: _scrollController,
                        children: <Widget>[
                          ListView.builder(
                            physics: const NeverScrollableScrollPhysics(),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10.0),
                            shrinkWrap: true,
                            itemCount: books.length,
                            itemBuilder: (BuildContext context, int index) {
                              final Entry entry = books[index];
                              return Padding(
                                padding: const EdgeInsets.all(5.0),
                                child: BookListItem(entry: entry),
                              );
                            },
                          ),
                          const SizedBox(height: 10.0),
                          if (loadingMore)
                            const SizedBox(
                              height: 80.0,
                              child: LoadingWidget(),
                            ),
                        ],
                      );
                    },
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
