import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/shared/theme/aurora_tokens.dart';
import 'package:aurora_music/features/shell/presentation/shell_sections.dart';

void main() {
  test(
    'Studio and Spotify import are navigable sections with title and icon',
    () {
      for (final section in [studioSection, spotifyImportSection]) {
        expect(shellSectionTitles[section], isNotNull);
        expect(shellSectionIcons[section], isNotNull);
      }
      expect(spotifyImportSection, isNot(studioSection));
      expect(shellSectionTitles.keys.toSet().length, shellSectionTitles.length);
      expect(
        primarySections(AuroraThemeKind.modern, mobile: false),
        isNot(contains(spotifyImportSection)),
      );
    },
  );
}
