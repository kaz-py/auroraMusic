import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/shortcuts/application/shortcut_service.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/playback/presentation/mini_player/mini_player_host.dart';
import 'package:aurora_music/features/shell/presentation/chrome_atelier.dart';
import 'package:aurora_music/features/shell/presentation/chrome_brasa.dart';
import 'package:aurora_music/features/shell/presentation/chrome_modern.dart';
import 'package:aurora_music/features/shell/presentation/chrome_slush.dart';

/// Lo que el shell pone a disposición de los chrome de cada tema: estado de
/// navegación y callbacks. Se construye en cada `build` de `AuroraShell`.
class ShellScope {
  const ShellScope({
    required this.controller,
    required this.section,
    required this.rail,
    required this.wide,
    required this.desktop,
    required this.jam,
    required this.jamOn,
    required this.friendsBadge,
    required this.playlist,
    required this.likesSelected,
    required this.spotifySearch,
    required this.settingsTabLabel,
    required this.shortcuts,
    required this.searchController,
    required this.searchFocus,
    required this.onNavigate,
    required this.onBack,
    required this.onForward,
    required this.canGoBack,
    required this.canGoForward,
    required this.onProfile,
    required this.onSearch,
    required this.onSearchChanged,
    required this.onStartJam,
    required this.onOpenJamPanel,
    required this.onCreatePlaylist,
    required this.onOpenLibrary,
    required this.miniPlayer,
    this.sidebarCollapsed = false,
    this.onToggleAside,
  });

  /// Hides or shows the right panel, for themes with their own buttons.
  final VoidCallback? onToggleAside;

  final AppController controller;

  /// Sección activa (ids de `shell_sections.dart`).
  final int section;

  /// Ancho ≥ 600 (carril/barra de escritorio), ≥ 900 (sidebar ancha) y ≥ 1200
  /// (con panel lateral derecho).
  final bool rail, wide, desktop;

  /// Jam del shell y si hay sesión conectada o reconectando.
  final JamController? jam;
  final bool jamOn;
  final int friendsBadge;

  /// Biblioteca: lista abierta y «Me gusta» seleccionado.
  final MusicPlaylist? playlist;
  final bool likesSelected;

  /// Buscar: la pestaña de Spotify está activa.
  final bool spotifySearch;

  /// Título de la pestaña activa de Ajustes.
  final String settingsTabLabel;

  final ShortcutService shortcuts;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final ValueChanged<int> onNavigate;

  /// Browser-style history: back (also closes chats/details first) and
  /// forward, with whether each has somewhere to go.
  final VoidCallback onBack, onForward;
  final bool canGoBack, canGoForward;

  /// Menú de perfil anclado al botón que recibe.
  final void Function(BuildContext anchor) onProfile;

  /// Búsqueda lanzada desde la barra superior / al cambiar el texto.
  final ValueChanged<String> onSearch, onSearchChanged;
  final VoidCallback onStartJam, onOpenJamPanel, onCreatePlaylist;
  final ValueChanged<MusicPlaylist> onOpenLibrary;

  /// Mini reproductor del shell para la ubicación pedida.
  final Widget Function(MiniPlayerPlacement placement) miniPlayer;

  /// El usuario plegó la barra izquierda: los temas muestran su carril de
  /// iconos aunque haya ancho para la barra completa.
  final bool sidebarCollapsed;

  Uint8List? get avatar => controller.profileAvatar;
}

/// Piezas de chrome que `AuroraShell.build()` ensambla. Un archivo
/// `chrome_<tema>.dart` por tema; el shell solo elige con [shellChromeFor].
///
/// La sección 6 (modo letras) queda FUERA de todo chrome: el shell la
/// resuelve antes de llamar a nada de aquí.
abstract class ShellChrome {
  const ShellChrome();

  /// Barra superior de escritorio (`null`: ninguna).
  Widget? topBar(BuildContext context, ShellScope scope);

  /// The sidebar takes the full window height and the top bar, content and
  /// player sit to its right.
  bool get topBarBesideSidebar => false;

  /// The desktop player floats over the bottom of the page instead of taking
  /// layout space; the page pads its own scroll end.
  bool playerOverContent(ShellScope shell) => false;

  /// Painted over the bottom of the page, under the floating player.
  Widget? playerFade(BuildContext context, ShellScope shell) => null;

  /// The shell draws the handle that hides the right panel. Themes with their
  /// own buttons return `false` and draw [asideReveal] when it is hidden.
  bool get asideSeam => true;

  /// Button over the page that brings a hidden right panel back.
  Widget? asideReveal(BuildContext context, ShellScope scope) => null;

  /// Barra lateral (`null`: ninguna). El shell solo la pide con carril.
  Widget? sidebar(BuildContext context, ShellScope scope);

  /// La barra izquierda se puede plegar a mano en esta disposición (con ancho
  /// para la barra completa). Modern la pliega sola en el reproductor.
  bool sidebarCollapsible(ShellScope scope) => scope.wide;

  /// Panel lateral derecho (`null`: ninguno); solo existe en escritorio
  /// (`scope.desktop`).
  Widget? aside(BuildContext context, ShellScope scope);

  /// Cabecera de la página (`null`: ninguna).
  Widget? header(BuildContext context, ShellScope scope);

  /// Aviso de error del controlador.
  Widget errorBanner(BuildContext context, ShellScope scope);

  /// Navegación inferior móvil (solo se pide sin carril).
  Widget bottomNavigation(BuildContext context, ShellScope scope);

  /// Fondo a ventana completa detrás de barra, sidebar, contenido y barra de
  /// reproducción (Modern: aura de portada). Por defecto no añade nada.
  Widget backdrop(BuildContext context, ShellScope scope, Widget child) =>
      child;

  /// Envuelve el contenido completo del cuerpo (tras cabecera y avisos).
  Widget contentFrame(BuildContext context, ShellScope scope, Widget child) =>
      child;

  /// Envuelve la página de la sección actual (transición entre secciones).
  Widget pageTransition(BuildContext context, ShellScope scope, Widget child) =>
      child;

  /// El tema pinta el marco de esta sección (titular, píldoras, tarjeta): el
  /// shell no añade su cabecera; ver [pageFrame].
  bool ownsPageFrame(ShellScope scope) => false;

  /// [child] dentro del marco del tema si la sección actual lo pide.
  Widget framed(BuildContext context, ShellScope scope, Widget child) =>
      ownsPageFrame(scope) ? pageFrame(context, scope, child) : child;

  /// Marco de página de las secciones que lo piden ([ownsPageFrame]).
  Widget pageFrame(BuildContext context, ShellScope scope, Widget child) =>
      child;

  /// Hides the floating mini player when this theme draws its own player
  /// elsewhere (e.g. in its sidebar); `null` (the default) never hides it.
  MiniPlayerSuppressor? get miniPlayerSuppressor => null;

  /// Página propia del tema para [section] (cola 5, ecualizador 13); `null`:
  /// la genérica.
  Widget? sectionOverride(
    BuildContext context,
    ShellScope scope,
    int section,
  ) => null;
}

/// Registro por tema, como `miniPlayerThemes`.
const Map<AuroraThemeKind, ShellChrome> shellChromes = {
  AuroraThemeKind.atelier: atelierChrome,
  AuroraThemeKind.modern: modernChrome,
  AuroraThemeKind.brasa: brasaChrome,
  AuroraThemeKind.slush: slushChrome,
};

ShellChrome shellChromeFor(AuroraThemeKind kind) => shellChromes[kind]!;
