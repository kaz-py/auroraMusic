import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/import/application/spotify_import.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The slice of the controller the Spotify import page talks to, with every
/// matching figure settable by the test.
class FakeImportController extends Fake implements AppController {
  FakeImportController(this.preferences);

  static Future<FakeImportController> create() async {
    SharedPreferences.setMockInitialValues({});
    return FakeImportController(await SharedPreferences.getInstance());
  }

  final _changes = ChangeNotifier();

  @override
  final SharedPreferences preferences;

  @override
  void addListener(VoidCallback listener) => _changes.addListener(listener);
  @override
  void removeListener(VoidCallback listener) =>
      _changes.removeListener(listener);

  @override
  List<Track> tracks = [];
  @override
  List<MusicPlaylist> playlists = [];
  @override
  String? error;
  @override
  bool spotifyMatching = false;
  @override
  int spotifyMatchDone = 0;
  @override
  int spotifyMatchTotal = 0;
  @override
  int spotifyImportFound = 0;
  @override
  int spotifyImportDoubtful = 0;
  @override
  int spotifyImportMissing = 0;

  SpotifyImportResult? picked;
  SpotifyImportSummary? summary;
  SpotifyReimportResult? reimported;
  SpotifyImportLinkInfo? linkInfo;
  final links = <String>[];
  int retries = 0, cancels = 0, picks = 0;

  @override
  Future<SpotifyImportResult?> pickSpotifyImport() async {
    picks++;
    return picked;
  }

  @override
  Future<SpotifyImportSummary?> importSpotifyData(
    SpotifyImportResult result,
  ) async => summary;

  @override
  Future<SpotifyImportSummary?> importSpotifyLinkToLibrary(String text) async {
    links.add(text);
    return summary;
  }

  @override
  Future<SpotifyReimportResult?> reimportLastSpotifyLink() async => reimported;

  @override
  Future<SpotifyImportLinkInfo?> lastSpotifyLink() async => linkInfo;

  @override
  Future<void> autoMatchSpotify() async => retries++;

  @override
  void cancelSpotifyMatch() => cancels++;
}
