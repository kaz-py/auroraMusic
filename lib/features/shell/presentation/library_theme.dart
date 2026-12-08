import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/themes/atelier/library_atelier.dart';
import 'package:aurora_music/features/shell/presentation/themes/modern/library_modern.dart';
import 'package:aurora_music/features/shell/presentation/themes/brasa/library_brasa.dart';
import 'package:aurora_music/features/shell/presentation/themes/slush/library_slush.dart';

/// A theme of the library page; each lives in
/// `themes/<theme>/library_<theme>.dart`.
abstract class LibraryTheme {
  const LibraryTheme();

  Widget buildPage(BuildContext context, LibraryPageData data);
}

const Map<AuroraThemeKind, LibraryTheme> libraryThemes = {
  AuroraThemeKind.atelier: AtelierLibraryTheme(),
  AuroraThemeKind.modern: ModernLibraryTheme(),
  AuroraThemeKind.brasa: BrasaLibraryTheme(),
  AuroraThemeKind.slush: SlushLibraryTheme(),
};

/// Library page entry point: lets the current theme lay out [data].
class ShellLibraryPage extends StatelessWidget {
  const ShellLibraryPage({super.key, required this.data});

  final LibraryPageData data;

  @override
  Widget build(BuildContext context) =>
      libraryThemes[themeKindOf(context)]!.buildPage(context, data);
}
