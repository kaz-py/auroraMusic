import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/shell/presentation/shell_sections.dart';
import 'package:aurora_music/shared/theme/aurora_tokens.dart';

void main() {
  test('Studio is a stable destination with a Spanish title', () {
    expect(shellSectionTitles[studioSection], 'Studio');
    expect(shellSectionIcons[studioSection], isNotNull);
  });

  test('the Studio entry only exists on desktop platforms', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(studioAvailable, isTrue);
    expect(
      primarySections(AuroraThemeKind.atelier, mobile: false),
      contains(studioSection),
    );

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(studioAvailable, isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(studioAvailable, isFalse);
    expect(
      primarySections(AuroraThemeKind.atelier, mobile: false),
      isNot(contains(studioSection)),
    );
    expect(
      primarySections(AuroraThemeKind.atelier, mobile: true),
      isNot(contains(studioSection)),
    );
  });
}
