import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/studio/application/studio_browse.dart';
import 'package:aurora_music/features/studio/application/studio_controller.dart';

import 'studio_fakes.dart';

const _local = Track(
  id: 'local',
  title: 'Puerto',
  artist: 'Bruma',
  localPath: '/puerto.opus',
);
const _listed = Track(id: 'listed', title: 'Faro', artist: 'Marea');
const _remote = Track(id: 'remote', title: 'Faro nuevo', artist: 'Otro');

void main() {
  StudioBrowse browse({Future<List<Track>> Function(String)? search}) =>
      StudioBrowse(
        library: () => const [_local, _listed],
        search: search,
        playlists: () => const [
          MusicPlaylist(id: 'p', name: 'Noche', trackIds: ['listed']),
        ],
      );

  test('imported tracks stay in playlists and downloads, not All', () {
    final imported = _local.copyWith(inLibrary: false);
    final state = StudioBrowse(
      library: () => [imported, _listed],
      playlists: () => const [
        MusicPlaylist(id: 'p', name: 'Imported', trackIds: ['local']),
      ],
    );
    expect(state.visible, [_listed]);
    state.select(StudioSource.playlists);
    expect(state.visible, [imported]);
    state.select(StudioSource.downloads);
    expect(state.visible, [imported]);
  });

  test('filters the library by collection and text', () {
    final state = browse();
    expect(state.visible, [_local, _listed]);
    state.select(StudioSource.downloads);
    expect(state.visible, [_local]);
    state.select(StudioSource.playlists);
    expect(state.visible, [_listed]);
    state.select(StudioSource.library);
    state.edit('brum');
    expect(state.visible, [_local]);
  });

  test(
    'a submitted search replaces the library until the text changes',
    () async {
      final state = browse(search: (_) async => const [_remote]);
      state.select(StudioSource.downloads);
      await state.submit('faro');
      expect(state.source, StudioSource.all);
      expect(state.visible, [_remote]);
      state.edit('faro');
      expect(state.visible, [_listed]);
    },
  );

  test('a failed search shows the real error', () async {
    final state = browse(search: (_) async => throw Exception('sin red'));
    await state.submit('faro');
    expect(state.error, 'sin red');
    expect(state.visible, isEmpty);
    expect(state.searching, isFalse);
  });

  test('names where a loaded track comes from', () {
    expect(studioOrigin(_local, const []), StudioOrigin.downloads);
    expect(studioOrigin(_listed, const [_listed]), StudioOrigin.library);
    expect(studioOrigin(_remote, const [_listed]), StudioOrigin.youtubeMusic);
  });

  test('the session clock runs only while the mixer is open', () async {
    var now = DateTime(2026);
    final controller = StudioController(
      backend: FakeMixerBackend(),
      pauseMainPlayer: () async {},
      outputDirectory: Directory.systemTemp,
      now: () => now,
    );
    addTearDown(controller.dispose);
    expect(controller.sessionElapsed, Duration.zero);
    await controller.enter();
    controller.setVisible(false);
    now = now.add(const Duration(minutes: 5));
    expect(controller.sessionElapsed, const Duration(minutes: 5));
    await controller.exit();
    expect(controller.sessionElapsed, Duration.zero);
  });
}
