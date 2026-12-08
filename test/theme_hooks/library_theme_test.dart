import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/shell/presentation/library_page.dart';
import 'package:aurora_music/features/shell/presentation/library_page_data.dart';
import 'package:aurora_music/features/shell/presentation/library_theme.dart';

import 'theme_hooks_helpers.dart';

class _Data extends Fake implements LibraryPageData {}

void main() {
  defaultLayoutTest<LibraryPageData, LibraryDefaultLayout, LibraryTheme>(
    'library',
    libraryThemes,
    (theme, context) => theme.buildPage(context, _Data()),
  );
}
