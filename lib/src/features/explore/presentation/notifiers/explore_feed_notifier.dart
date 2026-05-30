import 'package:flutter_ebook_app/src/common/common.dart';
import 'package:flutter_ebook_app/src/features/explore/data/repositories/repositories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ExploreFeedData = ({
  CategoryFeed popularFeed,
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
    final popularFeed = popularFeedSuccessOrFailure.feed;

    if (popularFeed == null) {
      throw popularFeedSuccessOrFailure.failure!.description;
    }

    return (popularFeed: popularFeed);
  }
}

final exploreFeedNotifierProvider =
    AutoDisposeAsyncNotifierProvider<ExploreFeedNotifier, ExploreFeedData>(
  ExploreFeedNotifier.new,
);
