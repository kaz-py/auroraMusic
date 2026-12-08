import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';

/// Song search for the "Add to Jam" sheet, with continuation paging.
extension JamControllerSearch on JamController {
  Future<void> search(String query) async {
    final generation = ++searchGeneration;
    query = query.trim();
    results = [];
    resultsToken = null;
    loadingMore = false;
    resultsQuery = query;
    searching = query.isNotEmpty;
    error = null;
    notifyChanged();
    if (query.isEmpty) return;
    if (query.length > 300) {
      searching = false;
      error = 'La búsqueda es demasiado larga.';
      notifyChanged();
      return;
    }
    try {
      final page = await app.source.searchPage(query, SearchKind.songs);
      if (!disposed && generation == searchGeneration) {
        results = page.tracks;
        resultsToken = page.continuation;
      }
    } catch (_) {
      if (!disposed && generation == searchGeneration) {
        error =
            'No se pudieron buscar canciones. Puedes agregar desde tu biblioteca.';
      }
    } finally {
      if (!disposed && generation == searchGeneration) {
        searching = false;
        notifyChanged();
      }
    }
  }

  /// Next page of the "Add" search (without repeating tracks).
  Future<void> loadMoreResults() async {
    final token = resultsToken;
    if (token == null || searching || loadingMore || disposed) return;
    final generation = searchGeneration;
    loadingMore = true;
    notifyChanged();
    try {
      final page = await app.source.searchPage(
        resultsQuery,
        SearchKind.songs,
        continuation: token,
      );
      if (disposed || generation != searchGeneration) return;
      final seen = {for (final t in results) t.id};
      results = [...results, ...page.tracks.where((t) => seen.add(t.id))];
      resultsToken = page.continuation;
    } catch (_) {
      if (!disposed && generation == searchGeneration) {
        resultsToken = null; // no retry loop: another search re-arms it
      }
    } finally {
      if (!disposed && generation == searchGeneration) {
        loadingMore = false;
        notifyChanged();
      }
    }
  }
}
