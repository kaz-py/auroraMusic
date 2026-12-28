import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/home/presentation/home_theme.dart';

import '../support/fakes.dart';

void main() {
  test('HomePageData carries the library, DJ and profile callbacks', () async {
    final c = await createTestController();
    addTearDown(() => closeTestController(c));
    final calls = <String>[];
    final data = HomePageData(
      controller: c,
      onSearch: () {},
      onDownloads: () {},
      onLikes: () {},
      onOpenPlaylist: (_) {},
      recommendations: const [],
      recommendedTracks: const [],
      personalized: false,
      followed: const [],
      onLibrary: () => calls.add('library'),
      onDjPage: () => calls.add('dj'),
      onProfile: () => calls.add('profile'),
    );
    data.onLibrary!();
    data.onDjPage!();
    data.onProfile!();
    expect(calls, ['library', 'dj', 'profile']);
  });
}
