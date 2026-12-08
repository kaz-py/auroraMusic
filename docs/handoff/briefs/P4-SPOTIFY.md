# Task P4-SPOTIFY — import Spotify «Me gusta» without Premium or a developer account

Owned: `lib/features/import/**`, `lib/app/spotify_coordinator.dart`, new files, their tests. You may add
one entry in `lib/features/settings/presentation/settings_library_sections.dart` to open the importer.
Rules: no Spotify OAuth, no Web API, no developer client ID, never impersonate Spotify's client; no
cookies. Audio always comes from YouTube through the existing pipeline.

Do:
1. Data export: parse Spotify's «Descargar tus datos» files — `YourLibrary.json` (keys `tracks`
   [artist, album, track, uri], `albums`, `artists`, `shows`…; be tolerant of missing/extra keys and
   of the zip containing it: accept the .json or the .zip, using the `archive` package only if it is
   already a dependency, otherwise .json only) and `Playlist1.json`-style playlist files if present.
   Extend `SpotifyImportParser`; validate input sizes (reject > 50 MB, > 50k tracks), no crashes on bad
   JSON (clear Spanish error).
2. Public playlist link: reuse `spotify_link_import.dart` (embed + catalog paging). Add «Reimportar»
   that adds only new tracks to the target and remembers the source link.
3. Matching: reuse `autoMatchSpotify` / `YoutubeMatcher` (`lib/features/*/…/youtube_match.dart`).
   Liked songs → Aurora favorites; albums/artists → followed artists (feed the DJ); playlists → playlists.
   Doubtful matches go to the existing review dialog. Run in the background with progress + cancel, and
   rate-limit searches (max 2 concurrent, small delay) so YouTube is not hammered; resumable if the app
   closes (persist the pending queue).
4. UI «Importar de Spotify» (desktop + phone): two cards — «Archivo de datos» (step-by-step guide:
   Spotify → Configuración → Privacidad → Descargar tus datos, wait for the email, pick the file) and
   «Lista pública» (guide: select all liked songs with Ctrl+A, add to a new public playlist, paste the
   link). Then progress/result: encontradas, dudosas («Revisar dudosas»), no encontradas. Follow the
   current theme widgets; Modern surfaces transparent with thin border.
Tests: parser (fixtures for tracks/albums/artists/playlists, malformed JSON, size limits), reimport
adds only new, matching pipeline with a fake source (concurrency limit, cancel, resume), UI (narrow +
text scale).
