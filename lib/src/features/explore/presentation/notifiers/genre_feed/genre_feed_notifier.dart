import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/features.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'genre_feed_notifier.g.dart';

typedef GenreFeedData = ({List<Entry> books, bool loadingMore});

@riverpod
class GenreFeedNotifier extends _$GenreFeedNotifier {
  GenreFeedNotifier() : super();

  late ExploreRepository _exploreRepository;
  late String _url;
  final Set<int> _loadedPages = <int>{};
  bool _hasMore = true;
  bool _isPaginating = false;

  @override
  Future<GenreFeedData> build(String url) async {
    _exploreRepository = ref.read(exploreRepositoryProvider);
    _url = url;
    _loadedPages
      ..clear()
      ..add(1);
    _hasMore = true;
    return (books: await _fetch(), loadingMore: false);
  }

  Future<void> fetch() async {
    _loadedPages
      ..clear()
      ..add(1);
    _hasMore = true;
    _isPaginating = false;
    state = AsyncValue.data((books: await _fetch(), loadingMore: false));
  }

  Future<List<Entry>> _fetch() async {
    state = const AsyncValue.loading();
    final successOrFailure = await _exploreRepository.getGenreFeed(_url);
    final success = successOrFailure.feed;
    final failure = successOrFailure.failure;
    if (success == null) {
      throw failure?.description ?? '';
    }
    return success.feed?.entry ?? [];
  }

  Future<void> paginate(int page) async {
    if (_isPaginating || !_hasMore || _loadedPages.contains(page)) return;

    state.maybeWhen(
      data: (data) async {
        _isPaginating = true;
        final List<Entry> books = data.books;
        state = AsyncValue.data((books: books, loadingMore: true));

        try {
          final successOrFailure =
              await _exploreRepository.getGenreFeed('$_url&page=$page');
          final success = successOrFailure.feed;
          final failure = successOrFailure.failure;
          if (success == null) {
            throw failure?.description ?? '';
          }

          final existingIds = books.map(_entryKey).toSet();
          final nextBooks = success.feed?.entry ?? [];
          final uniqueNewBooks = nextBooks
              .where((entry) => !existingIds.contains(_entryKey(entry)))
              .toList();

          _loadedPages.add(page);
          if (uniqueNewBooks.isEmpty) {
            _hasMore = false;
          }

          state = AsyncValue.data(
            (
              books: List<Entry>.from(books)..addAll(uniqueNewBooks),
              loadingMore: false,
            ),
          );
        } catch (error, stackTrace) {
          state = AsyncValue.error(error, stackTrace);
        } finally {
          _isPaginating = false;
        }
      },
      orElse: () {
        return;
      },
    );
  }

  String _entryKey(Entry entry) {
    return entry.id?.t ??
        (entry.link?.isNotEmpty ?? false ? entry.link!.first.href : null) ??
        '${entry.title?.t}-${entry.author?.name?.t}';
  }
}
