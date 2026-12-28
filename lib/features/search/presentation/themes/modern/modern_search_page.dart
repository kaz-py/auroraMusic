import 'package:aurora_music/shared/theme/modern_panel.dart';
import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/source_backend.dart';
import 'package:aurora_music/features/search/presentation/search_page_data.dart';
import 'package:aurora_music/features/search/presentation/themes/modern/modern_search_detail.dart';
import 'package:aurora_music/features/search/presentation/themes/modern/modern_search_header.dart';
import 'package:aurora_music/features/search/presentation/themes/modern/modern_search_results.dart';
import 'package:aurora_music/shared/theme/modern_outline.dart';
import 'package:aurora_music/shared/widgets/shell_empty_state.dart';

/// Distance from the end of the list at which the next page is requested.
const _loadMoreExtent = 600.0;

/// Room under the content for the floating player capsule.
const _capsuleClearance = kModernPlayerClearance;

/// Modern search page: header (field, chips, recents) plus the results of the
/// selected kind, or the detail of an opened album / artist.
class ModernSearchPage extends StatelessWidget {
  const ModernSearchPage({super.key, required this.data});

  final SearchPageData data;

  @override
  Widget build(BuildContext context) {
    final c = data.controller;
    final side = MediaQuery.sizeOf(context).width >= 700 ? 48.0 : 16.0;
    final detail = c.searchDetail;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical &&
            n.metrics.extentAfter < _loadMoreExtent &&
            detail == null &&
            c.hasMoreSearchResults &&
            c.searchError == null) {
          // Outside the notification: the UI cannot be notified mid-layout.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => c.loadMoreSearch(),
          );
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 24, side, 0),
            sliver: SliverToBoxAdapter(child: ModernSearchHeader(data: data)),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 24, side, _capsuleClearance),
            sliver: detail != null
                ? ModernSearchDetail(data: data, entry: detail)
                : _results(c),
          ),
        ],
      ),
    );
  }

  Widget _results(AppController c) {
    final entries =
        c.searchKind == SearchKind.albums || c.searchKind == SearchKind.artists;
    final count = entries ? c.searchEntries.length : c.searchResults.length;
    if (count == 0) return _empty(c);
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: _Title(c.searchKind)),
        ModernSearchResults(data: data),
        if (c.searchError != null || c.hasMoreSearchResults)
          SliverToBoxAdapter(child: _Footer(controller: c)),
      ],
    );
  }

  Widget _empty(AppController c) {
    if (c.searchError != null && !c.searching) {
      return SliverToBoxAdapter(
        child: Column(
          children: [
            SizedBox(
              height: 260,
              child: ShellEmptyState(
                icon: Icons.error_outline,
                title: 'No se pudo buscar',
                message: c.searchError!,
              ),
            ),
            ModernOutlineButton(
              label: 'Reintentar',
              icon: Icons.refresh,
              onPressed: () => c.search(c.searchQuery),
            ),
          ],
        ),
      );
    }
    final done = c.searchQuery.isNotEmpty && !c.searching;
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 320,
        child: ShellEmptyState(
          icon: Icons.travel_explore,
          title: c.searching
              ? 'Buscando tu próxima canción…'
              : done
              ? 'Sin resultados'
              : 'Encuentra algo que te mueva',
          message: c.searching
              ? 'La búsqueda puede tardar unos segundos.'
              : done
              ? 'Prueba con otro título o artista, o pega un enlace directo.'
              : 'Escribe un título, artista o pega un enlace compatible.',
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.kind);

  final SearchKind kind;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ModernSectionTitle(switch (kind) {
      SearchKind.songs => 'Canciones',
      SearchKind.albums => 'Álbumes',
      SearchKind.artists => 'Artistas',
      SearchKind.videos => 'Vídeos',
    }),
  );
}

class _Footer extends StatelessWidget {
  const _Footer({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          if (c.searchError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'No se pudieron cargar más resultados: ${c.searchError}',
                textAlign: TextAlign.center,
              ),
            ),
          if (c.hasMoreSearchResults)
            ModernOutlineButton(
              label: c.searchLoadingMore ? 'Cargando…' : 'Cargar más',
              icon: Icons.expand_more,
              onPressed: c.searchLoadingMore ? null : c.loadMoreSearch,
            ),
        ],
      ),
    );
  }
}
