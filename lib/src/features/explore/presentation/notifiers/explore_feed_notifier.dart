import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/explore/data/repositories/repositories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ExploreFeedData = ({
  CategoryFeed popularFeed,
  CategoryFeed recentFeed,
});

class ExploreFeedNotifier extends AutoDisposeAsyncNotifier<ExploreFeedData> {
  @override
  Future<ExploreFeedData> build() async {
    return _fetch();
  }

  Future<void> fetch() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetch);
  }

  Future<ExploreFeedData> _fetch() async {
    final exploreRepository = ref.read(exploreRepositoryProvider);
    final popularFeedSuccessOrFailure =
        await exploreRepository.getPopularExploreFeed();
    final recentFeedSuccessOrFailure =
        await exploreRepository.getRecentExploreFeed();
    final popularFeed = popularFeedSuccessOrFailure.feed;
    final recentFeed = recentFeedSuccessOrFailure.feed;

    if (popularFeed == null) {
      throw popularFeedSuccessOrFailure.failure!.description;
    }

    if (recentFeed == null) {
      throw recentFeedSuccessOrFailure.failure!.description;
    }

    return (popularFeed: popularFeed, recentFeed: recentFeed);
  }
}

final exploreFeedNotifierProvider =
    AutoDisposeAsyncNotifierProvider<ExploreFeedNotifier, ExploreFeedData>(
  ExploreFeedNotifier.new,
);
