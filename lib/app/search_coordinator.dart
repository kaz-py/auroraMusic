import 'dart:async';

import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/app/app_context.dart';
import 'package:aurora_music/app/app_state.dart';
import 'package:aurora_music/app/queue_engine.dart';

/// Search, search detail and recent searches.
class SearchCoordinator {
  SearchCoordinator(this.ctx, this.engine);

  final AppContext ctx;
  final QueueEngine engine;

  AppState get state => ctx.state;

  /// Searches [query]; a new query discards any response still in flight.
  Future<void> search(String query, {SearchKind? kind}) async {
    final generation = ++state.searchGeneration;
    state.searchQuery = query.trim();
    if (kind != null) state.searchKind = kind;
    state.searchDetail = null;
    state.searchError = null;
    state.searchLoadingMore = false;
    state.searchContinuation = null;
    state.searchResults = [];
    state.searchEntries = [];
    if (state.searchQuery.isEmpty) {
      state.searching = false;
      ctx.notify();
      return;
    }
    state.searching = true;
    state.error = null;
    unawaited(rememberSearch(state.searchQuery));
    ctx.notify();
    try {
      final page = await ctx.source.searchPage(
        state.searchQuery,
        state.searchKind,
      );
      if (generation != state.searchGeneration) return;
      state.searchResults = page.tracks;
      state.searchEntries = page.entries;
      state.searchContinuation = page.continuation;
      // Search results feed the DJ vector store.
      if (generation == state.searchGeneration) {
        unawaited(engine.embedDjTracks(state.searchResults));
      }
    } catch (exception) {
      if (generation == state.searchGeneration) {
        state.searchError = ctx.plain(exception);
      }
    } finally {
      if (generation == state.searchGeneration) {
        state.searching = false;
        ctx.notify();
      }
    }
  }

  Future<void> setSearchKind(SearchKind kind) =>
      kind == state.searchKind && state.searchQuery.isEmpty
      ? Future.value()
      : search(state.searchQuery, kind: kind);

  Future<void> loadMoreSearch() async {
    final token = state.searchContinuation;
    if (token == null || state.searching || state.searchLoadingMore) return;
    final generation = state.searchGeneration;
    state.searchLoadingMore = true;
    state.searchError = null;
    ctx.notify();
    try {
      final page = await ctx.source.searchPage(
        state.searchQuery,
        state.searchKind,
        continuation: token,
      );
      if (generation != state.searchGeneration) return;
      final tracks = {for (final t in state.searchResults) t.id};
      final entries = {for (final e in state.searchEntries) e.browseId};
      state.searchResults = [
        ...state.searchResults,
        ...page.tracks.where((t) => tracks.add(t.id)),
      ];
      state.searchEntries = [
        ...state.searchEntries,
        ...page.entries.where((e) => entries.add(e.browseId)),
      ];
      state.searchContinuation = page.continuation;
    } catch (exception) {
      if (generation == state.searchGeneration) {
        state.searchError = ctx.plain(exception);
      }
    } finally {
      if (generation == state.searchGeneration) {
        state.searchLoadingMore = false;
        ctx.notify();
      }
    }
  }

  void openArtist(String name) {
    final artist = primaryArtist(name);
    if (artist.isNotEmpty) unawaited(state.artistNavigator?.call(artist));
  }

  /// Searches for the artist by name and opens its profile with all its songs.
  Future<void> openArtistProfile(String name) async {
    try {
      final page = await ctx.source.searchPage(name, SearchKind.artists);
      final entry = page.entries.firstOrNull;
      if (entry == null) {
        state.error = 'No encontré el perfil de $name.';
        ctx.notify();
        return;
      }
      await openSearchEntry(entry);
    } catch (exception) {
      ctx.report(exception);
    }
  }

  Future<void> openSearchEntry(SearchEntry? entry) async {
    final generation = ++state.searchDetailGeneration;
    state.searchDetail = entry;
    state.searchDetailTracks = [];
    state.searchDetailError = null;
    state.searchDetailLoading = entry != null;
    ctx.notify();
    if (entry == null) return;
    try {
      final loaded = await ctx.source.browseTracks(entry);
      if (generation == state.searchDetailGeneration) {
        state.searchDetailTracks = loaded;
      }
    } catch (exception) {
      if (generation == state.searchDetailGeneration) {
        state.searchDetailError = ctx.plain(exception);
      }
    } finally {
      if (generation == state.searchDetailGeneration) {
        state.searchDetailLoading = false;
        ctx.notify();
      }
    }
  }

  Future<void> rememberSearch(String query) => ctx.preferences.setStringList(
    'recentSearches',
    [query, ...recentSearches.where((item) => item != query)].take(10).toList(),
  );

  List<String> get recentSearches =>
      ctx.preferences.getStringList('recentSearches') ?? const [];

  Future<void> removeRecentSearch(String query) async {
    await ctx.preferences.setStringList(
      'recentSearches',
      recentSearches.where((item) => item != query).toList(),
    );
    ctx.notify();
  }

  Future<void> clearRecentSearches() async {
    await ctx.preferences.remove('recentSearches');
    ctx.notify();
  }
}
